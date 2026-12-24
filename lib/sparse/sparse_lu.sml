(* Unsymmetric sparse LU factorization (Gilbert-Peierls left-looking PAQ = LU
   with partial threshold pivoting and KLU-style BTF block-triangular LU).

   Implements: SPARSE_LU *)
structure SparseLu :> SPARSE_LU =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure M = SparseMat
  structure DS = DynSparse
  structure LO = LinearOp
  structure O = SparseOrder

  type options = {
    ordering : O.ordering,
    btf : bool,
    equilibrate : bool,
    pivTol : real,
    refineSteps : int,
    limits : E.limits
  }

  val defaultOptions : options = {
    ordering = O.Colamd,
    btf = true,
    equilibrate = true,
    pivTol = 0.1,
    refineSteps = 1,
    limits = E.defaultLimits
  }

  type block_sym = {
    bStart : int,
    bSize : int,
    qPerm : int vector,
    bCp : int vector,
    bRi : int vector,
    bSrcIdx : int vector,
    singletonSrcIdx : int
  }

  type 'a symbolic = {
    dtype : 'a D.dtype,
    isComplex : bool,
    n : int,
    opts : options,
    patRowPtr : int vector,
    patColIdx : int vector,
    structurallySingular : bool,
    btfRowPerm : int vector,
    btfColPerm : int vector,
    blocks : block_sym vector,
    uOffRowPtr : int vector,
    uOffColIdx : int vector,
    uOffSrcIdx : int vector
  }

  datatype num_values =
      RealVals of RealVector.vector
    | CpxVals of RealVector.vector * RealVector.vector

  datatype block_fac =
      SingletonReal of real
    | SingletonCpx of real * real
    | BlockReal of {
        bSize : int,
        pPerm : int vector,
        qPerm : int vector,
        lCp : int vector,
        lRi : int vector,
        lVal : RealVector.vector,
        uCp : int vector,
        uRi : int vector,
        uVal : RealVector.vector,
        uDiag : RealVector.vector
      }
    | BlockCpx of {
        bSize : int,
        pPerm : int vector,
        qPerm : int vector,
        lCp : int vector,
        lRi : int vector,
        lRe : RealVector.vector,
        lIm : RealVector.vector,
        uCp : int vector,
        uRi : int vector,
        uRe : RealVector.vector,
        uIm : RealVector.vector,
        uDiagRe : RealVector.vector,
        uDiagIm : RealVector.vector
      }

  type 'a factor = {
    sym : 'a symbolic,
    aVal : num_values,
    dr : RealVector.vector,
    dc : RealVector.vector,
    hasScaling : bool,
    blockFacs : block_fac vector,
    uOffVal : num_values,
    nnzL : int,
    nnzU : int,
    signRe : real,
    signIm : real,
    logabsdet : real
  }

  val maxIntInf : IntInf.int =
    case Int.maxInt of
      SOME m => IntInf.fromInt m
    | NONE => IntInf.fromInt 1073741823

  (* ---- Dtype, Validation & Complex Utilities ---- *)

  fun sameDtypeId (a : D.dtype_id, b : D.dtype_id) : bool =
    case (a, b) of
      (D.Boxed x, D.Boxed y) => #id x = #id y
    | (D.Boxed _, _) => false
    | (_, D.Boxed _) => false
    | _ => a = b

  fun checkSupportedDtype (dt : 'a D.dtype) : bool =
    case D.id dt of
      D.F64 => false
    | D.F32 => false
    | D.C128 => true
    | D.C64 => true
    | _ => E.fail E.InvalidDtype
        ("SparseLu supports F64, F32, C128, C64; got " ^ D.name dt)

  fun checkSameDtype (dt1 : 'a D.dtype, dt2 : 'b D.dtype, who : string) : unit =
    if sameDtypeId (D.id dt1, D.id dt2) then ()
    else E.fail E.InvalidDtype
      (who ^ ": dtype mismatch (" ^ D.name dt1 ^ " vs " ^ D.name dt2 ^ ")")

  fun validateOptions (opts : options) : unit =
    let
      val tol = #pivTol opts
      val refSteps = #refineSteps opts
      val lim = #limits opts
    in
      if not (Real.isFinite tol) orelse tol < 0.0 orelse tol > 1.0 then
        E.fail E.InvalidOption
          ("SparseLu: pivTol must be finite and in [0.0, 1.0], got " ^ Real.toString tol)
      else if refSteps < 0 then
        E.fail E.InvalidOption
          ("SparseLu: refineSteps must be >= 0, got " ^ Int.toString refSteps)
      else if #maxDim lim < 0 orelse #maxNnz lim < 0 orelse #maxFactorNnz lim < 0 then
        E.fail E.InvalidOption "SparseLu: negative resource limit in options"
      else ()
    end

  fun hypot (a : real, b : real) : real =
    let
      val aa = Real.abs a
      val bb = Real.abs b
    in
      if not (Real.isFinite aa) orelse not (Real.isFinite bb) then
        if Real.isNan aa orelse Real.isNan bb then Real.posInf - Real.posInf
        else Real.posInf
      else if aa < bb then
        if Real.== (bb, 0.0) then 0.0
        else let val r = aa / bb in bb * Math.sqrt (1.0 + r * r) end
      else
        if Real.== (aa, 0.0) then 0.0
        else let val r = bb / aa in aa * Math.sqrt (1.0 + r * r) end
    end

  fun cDiv (ar : real, ai : real, br : real, bi : real) : real * real =
    if Real.abs br >= Real.abs bi then
      let
        val r = bi / br
        val d = br + r * bi
      in
        ((ar + r * ai) / d, (ai - r * ar) / d)
      end
    else
      let
        val r = br / bi
        val d = bi + r * br
      in
        ((ar * r + ai) / d, (ai * r - ar) / d)
      end

  fun extractSparseValuesAndCheck (csr : 'a M.t) : num_values =
    let
      val nnz = M.nnz csr
    in
      case DS.pack csr of
        DS.F64 mf =>
          let
            val rv = M.valuesReal mf
            fun loop i =
              if i >= nnz then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
              else E.fail E.NonFiniteInput "SparseLu: non-finite entry in matrix"
            val () = loop 0
          in
            RealVals rv
          end
      | DS.F32 _ =>
          let
            val v = M.values csr
            val t = T.fromVector (M.dtype csr) ([nnz], v)
            val arr = RealArray.array (nnz, 0.0)
            val tf = DT.unpackExn D.f64 (DT.pack (T.cast D.f64 t))
            val rv = T.toRealVector tf
            fun loop i =
              if i >= nnz then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then
                (RealArray.update (arr, i, RealVector.sub (rv, i)); loop (i + 1))
              else E.fail E.NonFiniteInput "SparseLu: non-finite entry in matrix"
            val () = loop 0
          in
            RealVals (RealArray.vector arr)
          end
      | DS.C128 _ =>
          let
            val v = M.values csr
            val t = T.fromVector (M.dtype csr) ([nnz], v)
            val tc = DT.unpackExn D.c128 (DT.pack t)
            val cv = T.toVector tc
            val reArr = RealArray.array (nnz, 0.0)
            val imArr = RealArray.array (nnz, 0.0)
            fun loop i =
              if i >= nnz then ()
              else
                let val {re, im} = Vector.sub (cv, i)
                in
                  if Real.isFinite re andalso Real.isFinite im then
                    (RealArray.update (reArr, i, re);
                     RealArray.update (imArr, i, im);
                     loop (i + 1))
                  else E.fail E.NonFiniteInput "SparseLu: non-finite entry in matrix"
                end
            val () = loop 0
          in
            CpxVals (RealArray.vector reArr, RealArray.vector imArr)
          end
      | DS.C64 _ =>
          let
            val v = M.values csr
            val t = T.fromVector (M.dtype csr) ([nnz], v)
            val tc = DT.unpackExn D.c128 (DT.pack (T.cast D.c128 t))
            val cv = T.toVector tc
            val reArr = RealArray.array (nnz, 0.0)
            val imArr = RealArray.array (nnz, 0.0)
            fun loop i =
              if i >= nnz then ()
              else
                let val {re, im} = Vector.sub (cv, i)
                in
                  if Real.isFinite re andalso Real.isFinite im then
                    (RealArray.update (reArr, i, re);
                     RealArray.update (imArr, i, im);
                     loop (i + 1))
                  else E.fail E.NonFiniteInput "SparseLu: non-finite entry in matrix"
                end
            val () = loop 0
          in
            CpxVals (RealArray.vector reArr, RealArray.vector imArr)
          end
      | _ => E.fail E.InvalidDtype
          ("SparseLu supports F64, F32, C128, C64; got " ^ D.name (M.dtype csr))
    end

  fun sortPairsAsc (arr : (int * int) array, lo : int, hi : int) : unit =
    let
      fun ins i =
        if i >= hi then ()
        else
          let
            val key as (kr, _) = Array.sub (arr, i)
            fun shift j =
              if j <= lo then Array.update (arr, lo, key)
              else
                let val prev as (pr, _) = Array.sub (arr, j - 1)
                in
                  if pr > kr then (Array.update (arr, j, prev); shift (j - 1))
                  else Array.update (arr, j, key)
                end
          in
            shift i;
            ins (i + 1)
          end
      fun mergeSort (l, r) =
        if r - l <= 24 then ins l
        else
          let
            val mid = l + (r - l) div 2
            val () = mergeSort (l, mid)
            val () = mergeSort (mid, r)
            val left = Vector.tabulate (mid - l, fn k => Array.sub (arr, l + k))
            val right = Vector.tabulate (r - mid, fn k => Array.sub (arr, mid + k))
            val nl = Vector.length left
            val nr = Vector.length right
            fun mrg (il, ir, dst) =
              if il >= nl andalso ir >= nr then ()
              else if il >= nl then
                (Array.update (arr, dst, Vector.sub (right, ir)); mrg (il, ir + 1, dst + 1))
              else if ir >= nr then
                (Array.update (arr, dst, Vector.sub (left, il)); mrg (il + 1, ir, dst + 1))
              else
                let
                  val a as (ar, _) = Vector.sub (left, il)
                  val b as (br, _) = Vector.sub (right, ir)
                in
                  if ar <= br then
                    (Array.update (arr, dst, a); mrg (il + 1, ir, dst + 1))
                  else
                    (Array.update (arr, dst, b); mrg (il, ir + 1, dst + 1))
                end
          in
            mrg (0, 0, l)
          end
    in
      if hi - lo <= 1 then () else mergeSort (lo, hi)
    end

  fun sortTriplesRealAsc (ri : int array, va : RealArray.array, lo : int, hi : int) : unit =
    let
      fun ins i =
        if i >= hi then ()
        else
          let
            val kr = Array.sub (ri, i)
            val kv = RealArray.sub (va, i)
            fun shift j =
              if j <= lo then
                (Array.update (ri, lo, kr); RealArray.update (va, lo, kv))
              else
                let val pr = Array.sub (ri, j - 1)
                in
                  if pr > kr then
                    (Array.update (ri, j, pr);
                     RealArray.update (va, j, RealArray.sub (va, j - 1));
                     shift (j - 1))
                  else
                    (Array.update (ri, j, kr); RealArray.update (va, j, kv))
                end
          in
            shift i;
            ins (i + 1)
          end
      fun mergeSort (l, r) =
        if r - l <= 24 then ins l
        else
          let
            val mid = l + (r - l) div 2
            val () = mergeSort (l, mid)
            val () = mergeSort (mid, r)
            val lenL = mid - l
            val lenR = r - mid
            val lRi = Vector.tabulate (lenL, fn k => Array.sub (ri, l + k))
            val lVa = RealVector.tabulate (lenL, fn k => RealArray.sub (va, l + k))
            val rRi = Vector.tabulate (lenR, fn k => Array.sub (ri, mid + k))
            val rVa = RealVector.tabulate (lenR, fn k => RealArray.sub (va, mid + k))
            fun mrg (il, ir, dst) =
              if il >= lenL andalso ir >= lenR then ()
              else if il >= lenL then
                (Array.update (ri, dst, Vector.sub (rRi, ir));
                 RealArray.update (va, dst, RealVector.sub (rVa, ir));
                 mrg (il, ir + 1, dst + 1))
              else if ir >= lenR then
                (Array.update (ri, dst, Vector.sub (lRi, il));
                 RealArray.update (va, dst, RealVector.sub (lVa, il));
                 mrg (il + 1, ir, dst + 1))
              else
                let
                  val ar = Vector.sub (lRi, il)
                  val br = Vector.sub (rRi, ir)
                in
                  if ar <= br then
                    (Array.update (ri, dst, ar);
                     RealArray.update (va, dst, RealVector.sub (lVa, il));
                     mrg (il + 1, ir, dst + 1))
                  else
                    (Array.update (ri, dst, br);
                     RealArray.update (va, dst, RealVector.sub (rVa, ir));
                     mrg (il, ir + 1, dst + 1))
                end
          in
            mrg (0, 0, l)
          end
    in
      if hi - lo <= 1 then () else mergeSort (lo, hi)
    end

  fun sortTriplesCpxAsc (ri : int array, reA : RealArray.array, imA : RealArray.array, lo : int, hi : int) : unit =
    let
      fun ins i =
        if i >= hi then ()
        else
          let
            val kr = Array.sub (ri, i)
            val kre = RealArray.sub (reA, i)
            val kim = RealArray.sub (imA, i)
            fun shift j =
              if j <= lo then
                (Array.update (ri, lo, kr);
                 RealArray.update (reA, lo, kre);
                 RealArray.update (imA, lo, kim))
              else
                let val pr = Array.sub (ri, j - 1)
                in
                  if pr > kr then
                    (Array.update (ri, j, pr);
                     RealArray.update (reA, j, RealArray.sub (reA, j - 1));
                     RealArray.update (imA, j, RealArray.sub (imA, j - 1));
                     shift (j - 1))
                  else
                    (Array.update (ri, j, kr);
                     RealArray.update (reA, j, kre);
                     RealArray.update (imA, j, kim))
                end
          in
            shift i;
            ins (i + 1)
          end
      fun mergeSort (l, r) =
        if r - l <= 24 then ins l
        else
          let
            val mid = l + (r - l) div 2
            val () = mergeSort (l, mid)
            val () = mergeSort (mid, r)
            val lenL = mid - l
            val lenR = r - mid
            val lRi = Vector.tabulate (lenL, fn k => Array.sub (ri, l + k))
            val lRe = RealVector.tabulate (lenL, fn k => RealArray.sub (reA, l + k))
            val lIm = RealVector.tabulate (lenL, fn k => RealArray.sub (imA, l + k))
            val rRi = Vector.tabulate (lenR, fn k => Array.sub (ri, mid + k))
            val rRe = RealVector.tabulate (lenR, fn k => RealArray.sub (reA, mid + k))
            val rIm = RealVector.tabulate (lenR, fn k => RealArray.sub (imA, mid + k))
            fun mrg (il, ir, dst) =
              if il >= lenL andalso ir >= lenR then ()
              else if il >= lenL then
                (Array.update (ri, dst, Vector.sub (rRi, ir));
                 RealArray.update (reA, dst, RealVector.sub (rRe, ir));
                 RealArray.update (imA, dst, RealVector.sub (rIm, ir));
                 mrg (il, ir + 1, dst + 1))
              else if ir >= lenR then
                (Array.update (ri, dst, Vector.sub (lRi, il));
                 RealArray.update (reA, dst, RealVector.sub (lRe, il));
                 RealArray.update (imA, dst, RealVector.sub (lIm, il));
                 mrg (il + 1, ir, dst + 1))
              else
                let
                  val ar = Vector.sub (lRi, il)
                  val br = Vector.sub (rRi, ir)
                in
                  if ar <= br then
                    (Array.update (ri, dst, ar);
                     RealArray.update (reA, dst, RealVector.sub (lRe, il));
                     RealArray.update (imA, dst, RealVector.sub (lIm, il));
                     mrg (il + 1, ir, dst + 1))
                  else
                    (Array.update (ri, dst, br);
                     RealArray.update (reA, dst, RealVector.sub (rRe, ir));
                     RealArray.update (imA, dst, RealVector.sub (rIm, ir));
                     mrg (il, ir + 1, dst + 1))
                end
          in
            mrg (0, 0, l)
          end
    in
      if hi - lo <= 1 then () else mergeSort (lo, hi)
    end

  fun permSign (perm : int vector) : int =
    let
      val n = Vector.length perm
      val vis = Array.array (n, false)
      fun loop (i, s) =
        if i >= n then s
        else if Array.sub (vis, i) then loop (i + 1, s)
        else
          let
            fun walk (u, len) =
              if Array.sub (vis, u) then len
              else (Array.update (vis, u, true); walk (Vector.sub (perm, u), len + 1))
            val cycLen = walk (i, 0)
            val s' = if (cycLen - 1) mod 2 = 1 then ~s else s
          in
            loop (i + 1, s')
          end
    in
      loop (0, 1)
    end

  (* ---- Symbolic Analysis ---- *)

  fun buildBlockSymFromEntries
      (bStart : int, bSize : int, rowEntriesRev : (int * int * int) list array,
       ord : O.ordering, userInvOpt : int vector option, qBtf : int vector) : block_sym =
    if bSize = 1 then
      let
        val singleIdx =
          case Array.sub (rowEntriesRev, 0) of
            (_, _, srcIdx) :: _ => srcIdx
          | [] => ~1
      in
        {
          bStart = bStart,
          bSize = 1,
          qPerm = Vector.fromList [0],
          bCp = Vector.fromList [0, 1],
          bRi = Vector.fromList [0],
          bSrcIdx = Vector.fromList [singleIdx],
          singletonSrcIdx = singleIdx
        }
      end
    else
      let
        val bRpArr = Array.array (bSize + 1, 0)
        fun countR (r, acc) =
          if r >= bSize then Array.update (bRpArr, bSize, acc)
          else
            (Array.update (bRpArr, r, acc);
             countR (r + 1, acc + List.length (Array.sub (rowEntriesRev, r))))
        val () = countR (0, 0)
        val bNnz = Array.sub (bRpArr, bSize)
        val bCiArr = Array.array (bNnz, 0)
        val colCounts = Array.array (bSize, 0)
        val pairs = Array.array (bNnz, (0, 0))
        val pairPos = ref 0
        fun fillCsr r =
          if r >= bSize then ()
          else
            let
              val s = Array.sub (bRpArr, r)
              val ents = Array.sub (rowEntriesRev, r)
              val len = List.length ents
              val tmp = Array.fromList (List.map (fn (_, c, src) => (c, src)) ents)
              val () = sortPairsAsc (tmp, 0, len)
              fun emit k =
                if k >= len then ()
                else
                  let
                    val (c, src) = Array.sub (tmp, k)
                  in
                    Array.update (bCiArr, s + k, c);
                    Array.update (colCounts, c, Array.sub (colCounts, c) + 1);
                    Array.update (pairs, !pairPos, (r, src));
                    pairPos := !pairPos + 1;
                    emit (k + 1)
                  end
            in
              emit 0;
              fillCsr (r + 1)
            end
        val () = fillCsr 0
        val bRp = Array.vector bRpArr
        val bCi = Array.vector bCiArr

        (* Convert block CSR to CSC *)
        val bCpArr = Array.array (bSize + 1, 0)
        fun prefC (c, acc) =
          if c >= bSize then Array.update (bCpArr, bSize, acc)
          else (Array.update (bCpArr, c, acc); prefC (c + 1, acc + Array.sub (colCounts, c)))
        val () = prefC (0, 0)
        val cursor = Array.tabulate (bSize, fn c => Array.sub (bCpArr, c))
        val cscPairs = Array.array (bNnz, (0, 0))
        fun scatR r =
          if r >= bSize then ()
          else
            let
              val s = Vector.sub (bRp, r)
              val e = Vector.sub (bRp, r + 1)
              fun step p =
                if p >= e then ()
                else
                  let
                    val c = Vector.sub (bCi, p)
                    val (_, src) = Array.sub (pairs, p)
                    val dst = Array.sub (cursor, c)
                  in
                    Array.update (cursor, c, dst + 1);
                    Array.update (cscPairs, dst, (r, src));
                    step (p + 1)
                  end
            in
              step s;
              scatR (r + 1)
            end
        val () = scatR 0
        fun sortCols c =
          if c >= bSize then ()
          else
            (sortPairsAsc (cscPairs, Array.sub (bCpArr, c), Array.sub (bCpArr, c + 1));
             sortCols (c + 1))
        val () = sortCols 0
        val bCp = Array.vector bCpArr
        val bRi = Vector.tabulate (bNnz, fn i => #1 (Array.sub (cscPairs, i)))
        val bSrcIdx = Vector.tabulate (bNnz, fn i => #2 (Array.sub (cscPairs, i)))

        val qPerm =
          case (ord, userInvOpt) of
            (O.UserPerm _, SOME invU) =>
              let
                val arr = Array.tabulate (bSize, fn lc =>
                  (Vector.sub (invU, Vector.sub (qBtf, bStart + lc)), lc))
                val () = sortPairsAsc (arr, 0, bSize)
              in
                Vector.tabulate (bSize, fn i => #2 (Array.sub (arr, i)))
              end
          | (O.Natural, _) => Vector.tabulate (bSize, fn i => i)
          | _ =>
              let
                val patMat = M.fromCsr D.bool {
                  rows = bSize,
                  cols = bSize,
                  rowPtr = bRp,
                  colIdx = bCi,
                  values = Vector.tabulate (bNnz, fn _ => true)
                }
              in
                O.computeOrder ord patMat
              end
      in
        {
          bStart = bStart,
          bSize = bSize,
          qPerm = qPerm,
          bCp = bCp,
          bRi = bRi,
          bSrcIdx = bSrcIdx,
          singletonSrcIdx = ~1
        }
      end

  fun analyze (opts : options) (a : 'a M.t) : 'a symbolic =
    let
      val dt = M.dtype a
      val isCpx = checkSupportedDtype dt
      val () = validateOptions opts
      val nrows = M.rows a
      val ncols = M.cols a
      val () =
        if nrows <> ncols then
          E.fail E.NotSquare
            ("SparseLu.analyze: expected square matrix, got "
             ^ Int.toString nrows ^ " x " ^ Int.toString ncols)
        else ()
      val n = nrows
      val lim = #limits opts
      val () =
        if n > #maxDim lim then
          E.fail E.LimitExceeded
            ("SparseLu.analyze: dimension " ^ Int.toString n
             ^ " exceeds maxDim " ^ Int.toString (#maxDim lim))
        else if M.nnz a > #maxNnz lim then
          E.fail E.LimitExceeded
            ("SparseLu.analyze: nnz " ^ Int.toString (M.nnz a)
             ^ " exceeds maxNnz " ^ Int.toString (#maxNnz lim))
        else ()
      val csr = M.toCsr a
      val _ = extractSparseValuesAndCheck csr
      val patRp = M.rowPtr csr
      val patCi = M.colIdx csr
    in
      if n = 0 then
        let
          val _ = O.computeOrder (#ordering opts) csr
        in
          {
            dtype = dt,
            isComplex = isCpx,
            n = 0,
            opts = opts,
            patRowPtr = patRp,
            patColIdx = patCi,
            structurallySingular = false,
            btfRowPerm = Vector.fromList [],
            btfColPerm = Vector.fromList [],
            blocks = Vector.fromList [],
            uOffRowPtr = Vector.fromList [0],
            uOffColIdx = Vector.fromList [],
            uOffSrcIdx = Vector.fromList []
          }
        end
      else if not (#btf opts) then
        let
          val qPerm = O.computeOrder (#ordering opts) csr
          val csc = M.toCsc csr
          val cp = M.colPtr csc
          val ri = M.rowIdx csc
          val nnz = Vector.length patCi
          (* Map CSC positions back to CSR srcIdx via binary search in patCi *)
          fun findSrc (r, c) =
            let
              val lo = Vector.sub (patRp, r)
              val hi = Vector.sub (patRp, r + 1)
              fun bsearch (l, h) =
                if l >= h then ~1
                else
                  let
                    val m = l + (h - l) div 2
                    val cm = Vector.sub (patCi, m)
                  in
                    if cm = c then m
                    else if cm < c then bsearch (m + 1, h)
                    else bsearch (l, m)
                  end
            in
              bsearch (lo, hi)
            end
          val bSrcIdx = Vector.tabulate (nnz, fn p =>
            let
              val r = Vector.sub (ri, p)
              (* Find col c containing p in cp *)
              fun findCol (l, h) =
                let
                  val m = l + (h - l) div 2
                in
                  if Vector.sub (cp, m + 1) <= p then findCol (m + 1, h)
                  else if Vector.sub (cp, m) > p then findCol (l, m)
                  else m
                end
              val c = findCol (0, n)
            in
              findSrc (r, c)
            end)
          val idPerm = Vector.tabulate (n, fn i => i)
          val blk : block_sym = {
            bStart = 0,
            bSize = n,
            qPerm = qPerm,
            bCp = cp,
            bRi = ri,
            bSrcIdx = bSrcIdx,
            singletonSrcIdx = if n = 1 andalso nnz > 0 then 0 else ~1
          }
        in
          {
            dtype = dt,
            isComplex = isCpx,
            n = n,
            opts = opts,
            patRowPtr = patRp,
            patColIdx = patCi,
            structurallySingular = false,
            btfRowPerm = idPerm,
            btfColPerm = idPerm,
            blocks = Vector.fromList [blk],
            uOffRowPtr = Vector.tabulate (n + 1, fn _ => 0),
            uOffColIdx = Vector.fromList [],
            uOffSrcIdx = Vector.fromList []
          }
        end
      else
        let
          val userInvOpt =
            case #ordering opts of
              O.UserPerm p =>
                let val _ = O.computeOrder (O.UserPerm p) csr
                in SOME (O.invertPerm p) end
            | _ => NONE
          val dm = O.dmperm csr
        in
          if #structuralRank dm < n then
            {
              dtype = dt,
              isComplex = isCpx,
              n = n,
              opts = opts,
              patRowPtr = patRp,
              patColIdx = patCi,
              structurallySingular = true,
              btfRowPerm = #rowPerm dm,
              btfColPerm = #colPerm dm,
              blocks = Vector.fromList [],
              uOffRowPtr = Vector.tabulate (n + 1, fn _ => 0),
              uOffColIdx = Vector.fromList [],
              uOffSrcIdx = Vector.fromList []
            }
          else
            let
              val pBtf = #rowPerm dm
              val qBtf = #colPerm dm
              val rBlocks = #rowBlocks dm
              val invPBtf = O.invertPerm pBtf
              val invQBtf = O.invertPerm qBtf
              val numBlocks = Vector.length rBlocks - 1
              val blockOfPos = Array.array (n, 0)
              fun markBlocks b =
                if b >= numBlocks then ()
                else
                  let
                    val s = Vector.sub (rBlocks, b)
                    val e = Vector.sub (rBlocks, b + 1)
                    fun fill i =
                      if i >= e then ()
                      else (Array.update (blockOfPos, i, b); fill (i + 1))
                  in
                    fill s;
                    markBlocks (b + 1)
                  end
              val () = markBlocks 0

              val blockRowAcc = Array.tabulate (numBlocks, fn b =>
                Array.array (Vector.sub (rBlocks, b + 1) - Vector.sub (rBlocks, b),
                             [] : (int * int * int) list))
              val uOffRows = Array.array (n, [] : (int * int) list)
              val uOffCounts = Array.array (n, 0)

              fun classifyRow origR =
                if origR >= n then ()
                else
                  let
                    val pr = Vector.sub (invPBtf, origR)
                    val br = Array.sub (blockOfPos, pr)
                    val bStart = Vector.sub (rBlocks, br)
                    val localR = pr - bStart
                    val s = Vector.sub (patRp, origR)
                    val e = Vector.sub (patRp, origR + 1)
                    val bRows = Array.sub (blockRowAcc, br)
                    fun step p =
                      if p >= e then ()
                      else
                        let
                          val origC = Vector.sub (patCi, p)
                          val pc = Vector.sub (invQBtf, origC)
                          val bc = Array.sub (blockOfPos, pc)
                        in
                          if bc = br then
                            let val localC = pc - bStart
                            in Array.update (bRows, localR, (localR, localC, p) :: Array.sub (bRows, localR)) end
                          else
                            (Array.update (uOffRows, pr, (pc, p) :: Array.sub (uOffRows, pr));
                             Array.update (uOffCounts, pr, Array.sub (uOffCounts, pr) + 1));
                          step (p + 1)
                        end
                  in
                    step s;
                    classifyRow (origR + 1)
                  end
              val () = classifyRow 0

              val uOffRpArr = Array.array (n + 1, 0)
              fun prefU (pr, acc) =
                if pr >= n then Array.update (uOffRpArr, n, acc)
                else (Array.update (uOffRpArr, pr, acc);
                      prefU (pr + 1, acc + Array.sub (uOffCounts, pr)))
              val () = prefU (0, 0)
              val uOffNnz = Array.sub (uOffRpArr, n)
              val uOffColArr = Array.array (uOffNnz, 0)
              val uOffSrcArr = Array.array (uOffNnz, 0)
              fun fillUOff pr =
                if pr >= n then ()
                else
                  let
                    val s = Array.sub (uOffRpArr, pr)
                    val ents = Array.sub (uOffRows, pr)
                    val len = List.length ents
                    val tmp = Array.fromList ents
                    val () = sortPairsAsc (tmp, 0, len)
                    fun cp k =
                      if k >= len then ()
                      else
                        let val (pc, src) = Array.sub (tmp, k)
                        in
                          Array.update (uOffColArr, s + k, pc);
                          Array.update (uOffSrcArr, s + k, src);
                          cp (k + 1)
                        end
                  in
                    cp 0;
                    fillUOff (pr + 1)
                  end
              val () = fillUOff 0

              val blocks = Vector.tabulate (numBlocks, fn b =>
                let
                  val bStart = Vector.sub (rBlocks, b)
                  val bSize = Vector.sub (rBlocks, b + 1) - bStart
                in
                  buildBlockSymFromEntries
                    (bStart, bSize, Array.sub (blockRowAcc, b), #ordering opts, userInvOpt, qBtf)
                end)
            in
              {
                dtype = dt,
                isComplex = isCpx,
                n = n,
                opts = opts,
                patRowPtr = patRp,
                patColIdx = patCi,
                structurallySingular = false,
                btfRowPerm = pBtf,
                btfColPerm = qBtf,
                blocks = blocks,
                uOffRowPtr = Array.vector uOffRpArr,
                uOffColIdx = Array.vector uOffColArr,
                uOffSrcIdx = Array.vector uOffSrcArr
              }
            end
        end
    end

  (* ---- Pattern Verification & Equilibration ---- *)

  fun checkPatternAndExtract (sym : 'a symbolic, a : 'a M.t, who : string)
      : 'a M.t * num_values =
    let
      val () = checkSameDtype (#dtype sym, M.dtype a, who)
      val nrows = M.rows a
      val ncols = M.cols a
      val () =
        if nrows <> ncols then
          E.fail E.NotSquare
            (who ^ ": expected square matrix, got "
             ^ Int.toString nrows ^ " x " ^ Int.toString ncols)
        else if nrows <> #n sym then
          E.fail E.PatternMismatch
            (who ^ ": dimension mismatch (" ^ Int.toString nrows
             ^ " <> " ^ Int.toString (#n sym) ^ ")")
        else ()
      val csr = M.toCsr a
      val vals = extractSparseValuesAndCheck csr
      val rp = M.rowPtr csr
      val ci = M.colIdx csr
      val patRp = #patRowPtr sym
      val patCi = #patColIdx sym
      val n = #n sym
      val () =
        if Vector.length ci <> Vector.length patCi then
          E.fail E.PatternMismatch (who ^ ": nnz differs from symbolic pattern")
        else ()
      fun chkRp i =
        if i > n then ()
        else if Vector.sub (rp, i) = Vector.sub (patRp, i) then chkRp (i + 1)
        else E.fail E.PatternMismatch (who ^ ": rowPtr differs from symbolic pattern")
      fun chkCi k =
        if k >= Vector.length ci then ()
        else if Vector.sub (ci, k) = Vector.sub (patCi, k) then chkCi (k + 1)
        else E.fail E.PatternMismatch (who ^ ": colIdx differs from symbolic pattern")
    in
      chkRp 0;
      chkCi 0;
      (csr, vals)
    end

  fun computeEquilibration (equilibrate : bool, n : int, csr : 'a M.t)
      : RealVector.vector * RealVector.vector * bool =
    if not equilibrate orelse n = 0 orelse M.nnz csr = 0 then
      (RealVector.tabulate (n, fn _ => 1.0),
       RealVector.tabulate (n, fn _ => 1.0),
       false)
    else
      let
        fun isGoodScale rv =
          let
            val len = RealVector.length rv
            fun loop i =
              if i >= len then true
              else
                let val x = RealVector.sub (rv, i)
                in Real.isFinite x andalso x > 1.0e~250 andalso x < 1.0e250 andalso loop (i + 1) end
          in
            loop 0
          end
        val mc = O.equilibrateMc64 csr
        val drMc = T.toRealVector (#rowScale mc)
        val dcMc = T.toRealVector (#colScale mc)
      in
        if #matched mc = n andalso isGoodScale drMc andalso isGoodScale dcMc then
          (drMc, dcMc, true)
        else
          let
            val rz = O.equilibrateRuiz {maxSweeps = 10, tol = 1.0e~2, symmetric = false} csr
            val drRz = T.toRealVector (#rowScale rz)
            val dcRz = T.toRealVector (#colScale rz)
          in
            if isGoodScale drRz andalso isGoodScale dcRz then
              (drRz, dcRz, true)
            else
              (RealVector.tabulate (n, fn _ => 1.0),
               RealVector.tabulate (n, fn _ => 1.0),
               false)
          end
      end

  (* ---- Gilbert-Peierls Left-Looking Numeric Block LU ---- *)

  fun factorBlockReal
      (bSym : block_sym, bVal : RealVector.vector, pivTol : real,
       maxTotalFactorNnz : int, usedFactorNnz : int) : block_fac * int * int * real =
    let
      val n = #bSize bSym
      val qPerm = #qPerm bSym
      val bCp = #bCp bSym
      val bRi = #bRi bSym
      val nnzB = Vector.length bRi
      val budget = maxTotalFactorNnz - usedFactorNnz

      val pinv = Array.array (n, ~1)
      val pPerm = Array.array (n, 0)
      val x = RealArray.array (n, 0.0)
      val mark = Array.array (n, ~1)
      val xi = Array.array (n, 0)
      val stkNode = Array.array (n, 0)
      val stkPos = Array.array (n, 0)
      val stkEnd = Array.array (n, 0)

      val lCp = Array.array (n + 1, 0)
      val uCp = Array.array (n + 1, 0)
      val initCap = Int.min (Int.max (16, budget + 1), Int.max (16, 2 * nnzB + n))
      val lRiRef = ref (Array.array (initCap, 0))
      val lValRef = ref (RealArray.array (initCap, 0.0))
      val uRiRef = ref (Array.array (initCap, 0))
      val uValRef = ref (RealArray.array (initCap, 0.0))
      val uDiag = RealArray.array (n, 0.0)
      val lnzRef = ref 0
      val unzRef = ref 0

      fun checkBudget (addL, addU) =
        let
          val tot = IntInf.+ (IntInf.fromInt usedFactorNnz,
                      IntInf.+ (IntInf.fromInt (!lnzRef + addL), IntInf.fromInt (!unzRef + addU)))
        in
          if IntInf.> (tot, IntInf.fromInt maxTotalFactorNnz) then
            E.fail E.FillLimitExceeded
              ("SparseLu: factor nnz " ^ IntInf.toString tot
               ^ " exceeds maxFactorNnz " ^ Int.toString maxTotalFactorNnz)
          else ()
        end

      fun ensureL need =
        let
          val cur = Array.length (!lRiRef)
          val used = !lnzRef
        in
          if used + need <= cur then ()
          else
            let
              val () = checkBudget (need, 0)
              val newCap = Int.max (used + need, Int.min (budget + 1, 2 * cur))
              val newRi = Array.array (newCap, 0)
              val newVal = RealArray.array (newCap, 0.0)
              val oldRi = !lRiRef
              val oldVal = !lValRef
              fun cp i =
                if i >= used then ()
                else (Array.update (newRi, i, Array.sub (oldRi, i));
                      RealArray.update (newVal, i, RealArray.sub (oldVal, i));
                      cp (i + 1))
            in
              cp 0;
              lRiRef := newRi;
              lValRef := newVal
            end
        end

      fun ensureU need =
        let
          val cur = Array.length (!uRiRef)
          val used = !unzRef
        in
          if used + need <= cur then ()
          else
            let
              val () = checkBudget (0, need)
              val newCap = Int.max (used + need, Int.min (budget + 1, 2 * cur))
              val newRi = Array.array (newCap, 0)
              val newVal = RealArray.array (newCap, 0.0)
              val oldRi = !uRiRef
              val oldVal = !uValRef
              fun cp i =
                if i >= used then ()
                else (Array.update (newRi, i, Array.sub (oldRi, i));
                      RealArray.update (newVal, i, RealArray.sub (oldVal, i));
                      cp (i + 1))
            in
              cp 0;
              uRiRef := newRi;
              uValRef := newVal
            end
        end

      fun factorCol k =
        if k >= n then ()
        else
          let
            val col = Vector.sub (qPerm, k)
            val bs = Vector.sub (bCp, col)
            val be = Vector.sub (bCp, col + 1)
            val topRef = ref n
            val lRiArr = !lRiRef
            val lValArr = !lValRef

            fun dfsReach start =
              let
                val j0 = Array.sub (pinv, start)
                val (s0, e0) =
                  if j0 = ~1 then (0, 0)
                  else (Array.sub (lCp, j0), Array.sub (lCp, j0 + 1))
                val () = Array.update (mark, start, k)
                val () = RealArray.update (x, start, 0.0)
                val () = Array.update (stkNode, 0, start)
                val () = Array.update (stkPos, 0, s0)
                val () = Array.update (stkEnd, 0, e0)
                fun loop sp =
                  if sp <= 0 then ()
                  else
                    let
                      val topIdx = sp - 1
                      val u = Array.sub (stkNode, topIdx)
                      val p = Array.sub (stkPos, topIdx)
                      val e = Array.sub (stkEnd, topIdx)
                    in
                      if p >= e then
                        let val t = !topRef - 1
                        in
                          topRef := t;
                          Array.update (xi, t, u);
                          loop topIdx
                        end
                      else
                        let
                          val () = Array.update (stkPos, topIdx, p + 1)
                          val v = Array.sub (lRiArr, p)
                        in
                          if Array.sub (mark, v) = k then loop sp
                          else
                            let
                              val jv = Array.sub (pinv, v)
                              val (sv, ev) =
                                if jv = ~1 then (0, 0)
                                else (Array.sub (lCp, jv), Array.sub (lCp, jv + 1))
                            in
                              Array.update (mark, v, k);
                              RealArray.update (x, v, 0.0);
                              Array.update (stkNode, sp, v);
                              Array.update (stkPos, sp, sv);
                              Array.update (stkEnd, sp, ev);
                              loop (sp + 1)
                            end
                        end
                    end
              in
                loop 1
              end

            fun reachLoop p =
              if p >= be then ()
              else
                let val r = Vector.sub (bRi, p)
                in
                  if Array.sub (mark, r) <> k then dfsReach r else ();
                  reachLoop (p + 1)
                end
            val () = reachLoop bs

            fun scatterLoop p =
              if p >= be then ()
              else
                let val r = Vector.sub (bRi, p)
                in
                  RealArray.update (x, r, RealArray.sub (x, r) + RealVector.sub (bVal, p));
                  scatterLoop (p + 1)
                end
            val () = scatterLoop bs

            val top = !topRef
            fun solveReach t =
              if t >= n then ()
              else
                let
                  val i = Array.sub (xi, t)
                  val j = Array.sub (pinv, i)
                in
                  if j <> ~1 then
                    let
                      val xj = RealArray.sub (x, i)
                      val ls = Array.sub (lCp, j)
                      val le = Array.sub (lCp, j + 1)
                      fun axpy p =
                        if p >= le then ()
                        else
                          let val r = Array.sub (lRiArr, p)
                          in
                            if r <> i then
                              RealArray.update (x, r, RealArray.sub (x, r) - RealArray.sub (lValArr, p) * xj)
                            else ();
                            axpy (p + 1)
                          end
                    in
                      axpy ls
                    end
                  else ();
                  solveReach (t + 1)
                end
            val () = solveReach top

            fun findMax (t, maxRow, maxAbs) =
              if t >= n then (maxRow, maxAbs)
              else
                let val i = Array.sub (xi, t)
                in
                  if Array.sub (pinv, i) = ~1 then
                    let
                      val av = Real.abs (RealArray.sub (x, i))
                    in
                      if not (Real.isFinite av) then
                        E.fail E.SingularMatrix "SparseLu: non-finite pivot encountered"
                      else if av > maxAbs then findMax (t + 1, i, av)
                      else findMax (t + 1, maxRow, maxAbs)
                    end
                  else findMax (t + 1, maxRow, maxAbs)
                end
            val (maxRow, maxAbs) = findMax (top, ~1, ~1.0)
            val () =
              if maxRow = ~1 orelse Real.== (maxAbs, 0.0) orelse not (Real.isFinite maxAbs) then
                E.fail E.SingularMatrix
                  ("SparseLu: numerically singular matrix at column " ^ Int.toString k)
              else ()

            fun okDiagCand cand =
              Array.sub (mark, cand) = k
              andalso Array.sub (pinv, cand) = ~1
              andalso Real.abs (RealArray.sub (x, cand)) >= pivTol * maxAbs
              andalso Real.abs (RealArray.sub (x, cand)) > 0.0

            val pivRow =
              if okDiagCand col then col
              else if okDiagCand k then k
              else maxRow

            val pivVal = RealArray.sub (x, pivRow)
            val () = Array.update (pinv, pivRow, k)
            val () = Array.update (pPerm, k, pivRow)
            val () = RealArray.update (uDiag, k, pivVal)

            fun countLU (t, lc, uc) =
              if t >= n then (lc, uc)
              else
                let
                  val i = Array.sub (xi, t)
                  val xv = RealArray.sub (x, i)
                in
                  if i = pivRow orelse Real.== (xv, 0.0) then countLU (t + 1, lc, uc)
                  else if Array.sub (pinv, i) <> ~1 then countLU (t + 1, lc, uc + 1)
                  else countLU (t + 1, lc + 1, uc)
                end
            val (lCount, uCount) = countLU (top, 1, 1)
            val () = checkBudget (lCount, uCount)
            val () = ensureU uCount
            val () = ensureL lCount
            val uRiOut = !uRiRef
            val uValOut = !uValRef
            val lRiOut = !lRiRef
            val lValOut = !lValRef

            val () = Array.update (uCp, k, !unzRef)
            val () = Array.update (lCp, k, !lnzRef)
            (* Put diagonal unit 1.0 in L first *)
            val l0 = !lnzRef
            val () = Array.update (lRiOut, l0, pivRow)
            val () = RealArray.update (lValOut, l0, 1.0)
            val () = lnzRef := l0 + 1

            fun emitLoop t =
              if t >= n then ()
              else
                let
                  val i = Array.sub (xi, t)
                  val xv = RealArray.sub (x, i)
                in
                  if i = pivRow then ()
                  else if Array.sub (pinv, i) <> ~1 then
                    if not (Real.== (xv, 0.0)) then
                      let val uPos = !unzRef
                      in
                        Array.update (uRiOut, uPos, Array.sub (pinv, i));
                        RealArray.update (uValOut, uPos, xv);
                        unzRef := uPos + 1
                      end
                    else ()
                  else
                    if not (Real.== (xv, 0.0)) then
                      let val lPos = !lnzRef
                      in
                        Array.update (lRiOut, lPos, i);
                        RealArray.update (lValOut, lPos, xv / pivVal);
                        lnzRef := lPos + 1
                      end
                    else ();
                  emitLoop (t + 1)
                end
            val () = emitLoop top
            (* Emit diagonal U[k, k] *)
            val uDiagPos = !unzRef
            val () = Array.update (uRiOut, uDiagPos, k)
            val () = RealArray.update (uValOut, uDiagPos, pivVal)
            val () = unzRef := uDiagPos + 1
            val () = Array.update (uCp, k + 1, !unzRef)
            val () = Array.update (lCp, k + 1, !lnzRef)
          in
            factorCol (k + 1)
          end

      val () = factorCol 0

      val lnz = !lnzRef
      val unz = !unzRef
      val lRiRaw = !lRiRef
      val lValRaw = !lValRef
      val uRiRaw = !uRiRef
      val uValRaw = !uValRef

      fun remapL p =
        if p >= lnz then ()
        else (Array.update (lRiRaw, p, Array.sub (pinv, Array.sub (lRiRaw, p))); remapL (p + 1))
      val () = remapL 0

      fun sortLU c =
        if c >= n then ()
        else
          (sortTriplesRealAsc (lRiRaw, lValRaw, Array.sub (lCp, c), Array.sub (lCp, c + 1));
           sortTriplesRealAsc (uRiRaw, uValRaw, Array.sub (uCp, c), Array.sub (uCp, c + 1));
           sortLU (c + 1))
      val () = sortLU 0

      val pPermV = Array.vector pPerm
      val sgn = ref (permSign pPermV * permSign qPerm)
      val logAbs = ref 0.0
      fun detLoop k =
        if k >= n then ()
        else
          let val d = RealArray.sub (uDiag, k)
          in
            if d < 0.0 then sgn := ~(!sgn) else ();
            logAbs := !logAbs + Math.ln (Real.abs d);
            detLoop (k + 1)
          end
      val () = detLoop 0

      val fac = BlockReal {
        bSize = n,
        pPerm = pPermV,
        qPerm = qPerm,
        lCp = Array.vector lCp,
        lRi = Vector.tabulate (lnz, fn i => Array.sub (lRiRaw, i)),
        lVal = RealVector.tabulate (lnz, fn i => RealArray.sub (lValRaw, i)),
        uCp = Array.vector uCp,
        uRi = Vector.tabulate (unz, fn i => Array.sub (uRiRaw, i)),
        uVal = RealVector.tabulate (unz, fn i => RealArray.sub (uValRaw, i)),
        uDiag = RealArray.vector uDiag
      }
    in
      (fac, lnz, unz, !logAbs)
    end

  fun factorBlockCpx
      (bSym : block_sym, bRe : RealVector.vector, bIm : RealVector.vector, pivTol : real,
       maxTotalFactorNnz : int, usedFactorNnz : int) : block_fac * int * int * real * real * real =
    let
      val n = #bSize bSym
      val qPerm = #qPerm bSym
      val bCp = #bCp bSym
      val bRi = #bRi bSym
      val nnzB = Vector.length bRi
      val budget = maxTotalFactorNnz - usedFactorNnz

      val pinv = Array.array (n, ~1)
      val pPerm = Array.array (n, 0)
      val xRe = RealArray.array (n, 0.0)
      val xIm = RealArray.array (n, 0.0)
      val mark = Array.array (n, ~1)
      val xi = Array.array (n, 0)
      val stkNode = Array.array (n, 0)
      val stkPos = Array.array (n, 0)
      val stkEnd = Array.array (n, 0)

      val lCp = Array.array (n + 1, 0)
      val uCp = Array.array (n + 1, 0)
      val initCap = Int.min (Int.max (16, budget + 1), Int.max (16, 2 * nnzB + n))
      val lRiRef = ref (Array.array (initCap, 0))
      val lReRef = ref (RealArray.array (initCap, 0.0))
      val lImRef = ref (RealArray.array (initCap, 0.0))
      val uRiRef = ref (Array.array (initCap, 0))
      val uReRef = ref (RealArray.array (initCap, 0.0))
      val uImRef = ref (RealArray.array (initCap, 0.0))
      val uDiagRe = RealArray.array (n, 0.0)
      val uDiagIm = RealArray.array (n, 0.0)
      val lnzRef = ref 0
      val unzRef = ref 0

      fun checkBudget (addL, addU) =
        let
          val tot = IntInf.+ (IntInf.fromInt usedFactorNnz,
                      IntInf.+ (IntInf.fromInt (!lnzRef + addL), IntInf.fromInt (!unzRef + addU)))
        in
          if IntInf.> (tot, IntInf.fromInt maxTotalFactorNnz) then
            E.fail E.FillLimitExceeded
              ("SparseLu: factor nnz " ^ IntInf.toString tot
               ^ " exceeds maxFactorNnz " ^ Int.toString maxTotalFactorNnz)
          else ()
        end

      fun ensureL need =
        let
          val cur = Array.length (!lRiRef)
          val used = !lnzRef
        in
          if used + need <= cur then ()
          else
            let
              val () = checkBudget (need, 0)
              val newCap = Int.max (used + need, Int.min (budget + 1, 2 * cur))
              val newRi = Array.array (newCap, 0)
              val newRe = RealArray.array (newCap, 0.0)
              val newIm = RealArray.array (newCap, 0.0)
              val oldRi = !lRiRef
              val oldRe = !lReRef
              val oldIm = !lImRef
              fun cp i =
                if i >= used then ()
                else (Array.update (newRi, i, Array.sub (oldRi, i));
                      RealArray.update (newRe, i, RealArray.sub (oldRe, i));
                      RealArray.update (newIm, i, RealArray.sub (oldIm, i));
                      cp (i + 1))
            in
              cp 0;
              lRiRef := newRi;
              lReRef := newRe;
              lImRef := newIm
            end
        end

      fun ensureU need =
        let
          val cur = Array.length (!uRiRef)
          val used = !unzRef
        in
          if used + need <= cur then ()
          else
            let
              val () = checkBudget (0, need)
              val newCap = Int.max (used + need, Int.min (budget + 1, 2 * cur))
              val newRi = Array.array (newCap, 0)
              val newRe = RealArray.array (newCap, 0.0)
              val newIm = RealArray.array (newCap, 0.0)
              val oldRi = !uRiRef
              val oldRe = !uReRef
              val oldIm = !uImRef
              fun cp i =
                if i >= used then ()
                else (Array.update (newRi, i, Array.sub (oldRi, i));
                      RealArray.update (newRe, i, RealArray.sub (oldRe, i));
                      RealArray.update (newIm, i, RealArray.sub (oldIm, i));
                      cp (i + 1))
            in
              cp 0;
              uRiRef := newRi;
              uReRef := newRe;
              uImRef := newIm
            end
        end

      fun factorCol k =
        if k >= n then ()
        else
          let
            val col = Vector.sub (qPerm, k)
            val bs = Vector.sub (bCp, col)
            val be = Vector.sub (bCp, col + 1)
            val topRef = ref n
            val lRiArr = !lRiRef
            val lReArr = !lReRef
            val lImArr = !lImRef

            fun dfsReach start =
              let
                val j0 = Array.sub (pinv, start)
                val (s0, e0) =
                  if j0 = ~1 then (0, 0)
                  else (Array.sub (lCp, j0), Array.sub (lCp, j0 + 1))
                val () = Array.update (mark, start, k)
                val () = RealArray.update (xRe, start, 0.0)
                val () = RealArray.update (xIm, start, 0.0)
                val () = Array.update (stkNode, 0, start)
                val () = Array.update (stkPos, 0, s0)
                val () = Array.update (stkEnd, 0, e0)
                fun loop sp =
                  if sp <= 0 then ()
                  else
                    let
                      val topIdx = sp - 1
                      val u = Array.sub (stkNode, topIdx)
                      val p = Array.sub (stkPos, topIdx)
                      val e = Array.sub (stkEnd, topIdx)
                    in
                      if p >= e then
                        let val t = !topRef - 1
                        in
                          topRef := t;
                          Array.update (xi, t, u);
                          loop topIdx
                        end
                      else
                        let
                          val () = Array.update (stkPos, topIdx, p + 1)
                          val v = Array.sub (lRiArr, p)
                        in
                          if Array.sub (mark, v) = k then loop sp
                          else
                            let
                              val jv = Array.sub (pinv, v)
                              val (sv, ev) =
                                if jv = ~1 then (0, 0)
                                else (Array.sub (lCp, jv), Array.sub (lCp, jv + 1))
                            in
                              Array.update (mark, v, k);
                              RealArray.update (xRe, v, 0.0);
                              RealArray.update (xIm, v, 0.0);
                              Array.update (stkNode, sp, v);
                              Array.update (stkPos, sp, sv);
                              Array.update (stkEnd, sp, ev);
                              loop (sp + 1)
                            end
                        end
                    end
              in
                loop 1
              end

            fun reachLoop p =
              if p >= be then ()
              else
                let val r = Vector.sub (bRi, p)
                in
                  if Array.sub (mark, r) <> k then dfsReach r else ();
                  reachLoop (p + 1)
                end
            val () = reachLoop bs

            fun scatterLoop p =
              if p >= be then ()
              else
                let val r = Vector.sub (bRi, p)
                in
                  RealArray.update (xRe, r, RealArray.sub (xRe, r) + RealVector.sub (bRe, p));
                  RealArray.update (xIm, r, RealArray.sub (xIm, r) + RealVector.sub (bIm, p));
                  scatterLoop (p + 1)
                end
            val () = scatterLoop bs

            val top = !topRef
            fun solveReach t =
              if t >= n then ()
              else
                let
                  val i = Array.sub (xi, t)
                  val j = Array.sub (pinv, i)
                in
                  if j <> ~1 then
                    let
                      val xjr = RealArray.sub (xRe, i)
                      val xji = RealArray.sub (xIm, i)
                      val ls = Array.sub (lCp, j)
                      val le = Array.sub (lCp, j + 1)
                      fun axpy p =
                        if p >= le then ()
                        else
                          let val r = Array.sub (lRiArr, p)
                          in
                            if r <> i then
                              let
                                val lr = RealArray.sub (lReArr, p)
                                val li = RealArray.sub (lImArr, p)
                              in
                                RealArray.update (xRe, r, RealArray.sub (xRe, r) - (lr * xjr - li * xji));
                                RealArray.update (xIm, r, RealArray.sub (xIm, r) - (lr * xji + li * xjr))
                              end
                            else ();
                            axpy (p + 1)
                          end
                    in
                      axpy ls
                    end
                  else ();
                  solveReach (t + 1)
                end
            val () = solveReach top

            fun findMax (t, maxRow, maxAbs) =
              if t >= n then (maxRow, maxAbs)
              else
                let val i = Array.sub (xi, t)
                in
                  if Array.sub (pinv, i) = ~1 then
                    let
                      val av = hypot (RealArray.sub (xRe, i), RealArray.sub (xIm, i))
                    in
                      if not (Real.isFinite av) then
                        E.fail E.SingularMatrix "SparseLu: non-finite pivot encountered"
                      else if av > maxAbs then findMax (t + 1, i, av)
                      else findMax (t + 1, maxRow, maxAbs)
                    end
                  else findMax (t + 1, maxRow, maxAbs)
                end
            val (maxRow, maxAbs) = findMax (top, ~1, ~1.0)
            val () =
              if maxRow = ~1 orelse Real.== (maxAbs, 0.0) orelse not (Real.isFinite maxAbs) then
                E.fail E.SingularMatrix
                  ("SparseLu: numerically singular matrix at column " ^ Int.toString k)
              else ()

            fun okDiagCand cand =
              Array.sub (mark, cand) = k
              andalso Array.sub (pinv, cand) = ~1
              andalso let val av = hypot (RealArray.sub (xRe, cand), RealArray.sub (xIm, cand))
                      in av >= pivTol * maxAbs andalso av > 0.0 end

            val pivRow =
              if okDiagCand col then col
              else if okDiagCand k then k
              else maxRow

            val pivRe = RealArray.sub (xRe, pivRow)
            val pivIm = RealArray.sub (xIm, pivRow)
            val () = Array.update (pinv, pivRow, k)
            val () = Array.update (pPerm, k, pivRow)
            val () = RealArray.update (uDiagRe, k, pivRe)
            val () = RealArray.update (uDiagIm, k, pivIm)

            fun countLU (t, lc, uc) =
              if t >= n then (lc, uc)
              else
                let
                  val i = Array.sub (xi, t)
                  val xr = RealArray.sub (xRe, i)
                  val xiVal = RealArray.sub (xIm, i)
                in
                  if i = pivRow orelse (Real.== (xr, 0.0) andalso Real.== (xiVal, 0.0)) then
                    countLU (t + 1, lc, uc)
                  else if Array.sub (pinv, i) <> ~1 then countLU (t + 1, lc, uc + 1)
                  else countLU (t + 1, lc + 1, uc)
                end
            val (lCount, uCount) = countLU (top, 1, 1)
            val () = checkBudget (lCount, uCount)
            val () = ensureU uCount
            val () = ensureL lCount
            val uRiOut = !uRiRef
            val uReOut = !uReRef
            val uImOut = !uImRef
            val lRiOut = !lRiRef
            val lReOut = !lReRef
            val lImOut = !lImRef

            val () = Array.update (uCp, k, !unzRef)
            val () = Array.update (lCp, k, !lnzRef)
            val l0 = !lnzRef
            val () = Array.update (lRiOut, l0, pivRow)
            val () = RealArray.update (lReOut, l0, 1.0)
            val () = RealArray.update (lImOut, l0, 0.0)
            val () = lnzRef := l0 + 1

            fun emitLoop t =
              if t >= n then ()
              else
                let
                  val i = Array.sub (xi, t)
                  val xr = RealArray.sub (xRe, i)
                  val xiVal = RealArray.sub (xIm, i)
                  val isZ = Real.== (xr, 0.0) andalso Real.== (xiVal, 0.0)
                in
                  if i = pivRow then ()
                  else if Array.sub (pinv, i) <> ~1 then
                    if not isZ then
                      let val uPos = !unzRef
                      in
                        Array.update (uRiOut, uPos, Array.sub (pinv, i));
                        RealArray.update (uReOut, uPos, xr);
                        RealArray.update (uImOut, uPos, xiVal);
                        unzRef := uPos + 1
                      end
                    else ()
                  else
                    if not isZ then
                      let
                        val (qr, qi) = cDiv (xr, xiVal, pivRe, pivIm)
                        val lPos = !lnzRef
                      in
                        Array.update (lRiOut, lPos, i);
                        RealArray.update (lReOut, lPos, qr);
                        RealArray.update (lImOut, lPos, qi);
                        lnzRef := lPos + 1
                      end
                    else ();
                  emitLoop (t + 1)
                end
            val () = emitLoop top
            val uDiagPos = !unzRef
            val () = Array.update (uRiOut, uDiagPos, k)
            val () = RealArray.update (uReOut, uDiagPos, pivRe)
            val () = RealArray.update (uImOut, uDiagPos, pivIm)
            val () = unzRef := uDiagPos + 1
            val () = Array.update (uCp, k + 1, !unzRef)
            val () = Array.update (lCp, k + 1, !lnzRef)
          in
            factorCol (k + 1)
          end

      val () = factorCol 0

      val lnz = !lnzRef
      val unz = !unzRef
      val lRiRaw = !lRiRef
      val lReRaw = !lReRef
      val lImRaw = !lImRef
      val uRiRaw = !uRiRef
      val uReRaw = !uReRef
      val uImRaw = !uImRef

      fun remapL p =
        if p >= lnz then ()
        else (Array.update (lRiRaw, p, Array.sub (pinv, Array.sub (lRiRaw, p))); remapL (p + 1))
      val () = remapL 0

      fun sortLU c =
        if c >= n then ()
        else
          (sortTriplesCpxAsc (lRiRaw, lReRaw, lImRaw, Array.sub (lCp, c), Array.sub (lCp, c + 1));
           sortTriplesCpxAsc (uRiRaw, uReRaw, uImRaw, Array.sub (uCp, c), Array.sub (uCp, c + 1));
           sortLU (c + 1))
      val () = sortLU 0

      val pPermV = Array.vector pPerm
      val sgnR = ref (Real.fromInt (permSign pPermV * permSign qPerm))
      val sgnI = ref 0.0
      val logAbs = ref 0.0
      fun detLoop k =
        if k >= n then ()
        else
          let
            val dr = RealArray.sub (uDiagRe, k)
            val di = RealArray.sub (uDiagIm, k)
            val mag = hypot (dr, di)
            val ur = dr / mag
            val ui = di / mag
            val sr = !sgnR
            val si = !sgnI
            val nr = sr * ur - si * ui
            val ni = sr * ui + si * ur
            val nm = hypot (nr, ni)
          in
            logAbs := !logAbs + Math.ln mag;
            sgnR := nr / nm;
            sgnI := ni / nm;
            detLoop (k + 1)
          end
      val () = detLoop 0

      val fac = BlockCpx {
        bSize = n,
        pPerm = pPermV,
        qPerm = qPerm,
        lCp = Array.vector lCp,
        lRi = Vector.tabulate (lnz, fn i => Array.sub (lRiRaw, i)),
        lRe = RealVector.tabulate (lnz, fn i => RealArray.sub (lReRaw, i)),
        lIm = RealVector.tabulate (lnz, fn i => RealArray.sub (lImRaw, i)),
        uCp = Array.vector uCp,
        uRi = Vector.tabulate (unz, fn i => Array.sub (uRiRaw, i)),
        uRe = RealVector.tabulate (unz, fn i => RealArray.sub (uReRaw, i)),
        uIm = RealVector.tabulate (unz, fn i => RealArray.sub (uImRaw, i)),
        uDiagRe = RealArray.vector uDiagRe,
        uDiagIm = RealArray.vector uDiagIm
      }
    in
      (fac, lnz, unz, !sgnR, !sgnI, !logAbs)
    end

  (* ---- Numeric Factorize & Refactor ---- *)

  fun factorizeNumeric (sym : 'a symbolic, csr : 'a M.t, aVal : num_values) : 'a factor =
    let
      val n = #n sym
      val opts = #opts sym
      val () =
        if #structurallySingular sym then
          E.fail E.SingularMatrix "SparseLu: matrix is structurally singular"
        else ()
      val maxFactorNnz = #maxFactorNnz (#limits opts)
      val minFactorNnz = IntInf.* (IntInf.fromInt 2, IntInf.fromInt n)
      val () =
        if IntInf.> (minFactorNnz, IntInf.fromInt maxFactorNnz) then
          E.fail E.FillLimitExceeded
            ("SparseLu: minimum factor nnz " ^ IntInf.toString minFactorNnz
             ^ " exceeds maxFactorNnz " ^ Int.toString maxFactorNnz)
        else ()
      val (dr, dc, hasScaling) = computeEquilibration (#equilibrate opts, n, csr)
    in
      if n = 0 then
        {
          sym = sym,
          aVal = aVal,
          dr = dr,
          dc = dc,
          hasScaling = false,
          blockFacs = Vector.fromList [],
          uOffVal = if #isComplex sym then CpxVals (RealVector.fromList [], RealVector.fromList [])
                    else RealVals (RealVector.fromList []),
          nnzL = 0,
          nnzU = 0,
          signRe = 1.0,
          signIm = 0.0,
          logabsdet = 0.0
        }
      else
        let
          val pBtf = #btfRowPerm sym
          val qBtf = #btfColPerm sym
          val blocks = #blocks sym
          val numBlocks = Vector.length blocks
          val uOffRp = #uOffRowPtr sym
          val uOffCi = #uOffColIdx sym
          val uOffSrc = #uOffSrcIdx sym
          val uOffNnz = Vector.length uOffCi

          (* Map CSR entry index -> (origR, origC) is not needed if we scale per-position via pBtf/qBtf! *)
          fun scaleLogSum (i, acc) =
            if i >= n then acc
            else scaleLogSum (i + 1, acc - Math.ln (RealVector.sub (dr, i)) - Math.ln (RealVector.sub (dc, i)))
          val scaleLogCorr = if hasScaling then scaleLogSum (0, 0.0) else 0.0
          val btfSign = permSign pBtf * permSign qBtf
        in
          case aVal of
            RealVals aRv =>
              let
                val uOffRv = RealVector.tabulate (uOffNnz, fn p =>
                  let
                    (* Find row pr for p? Better: build uOffRv row by row! *)
                    val src = Vector.sub (uOffSrc, p)
                  in
                    RealVector.sub (aRv, src)
                  end)
                val uOffScaled =
                  if not hasScaling then uOffRv
                  else
                    let
                      val arr = RealArray.array (uOffNnz, 0.0)
                      fun loopPr pr =
                        if pr >= n then ()
                        else
                          let
                            val s = Vector.sub (uOffRp, pr)
                            val e = Vector.sub (uOffRp, pr + 1)
                            val dri = RealVector.sub (dr, Vector.sub (pBtf, pr))
                            fun step p =
                              if p >= e then ()
                              else
                                let
                                  val pc = Vector.sub (uOffCi, p)
                                  val dcj = RealVector.sub (dc, Vector.sub (qBtf, pc))
                                in
                                  RealArray.update (arr, p, dri * RealVector.sub (uOffRv, p) * dcj);
                                  step (p + 1)
                                end
                          in
                            step s;
                            loopPr (pr + 1)
                          end
                      val () = loopPr 0
                    in
                      RealArray.vector arr
                    end

                val nnzLRef = ref 0
                val nnzURef = ref 0
                val sgnRef = ref btfSign
                val logAbsRef = ref scaleLogCorr

                val blockFacs = Vector.tabulate (numBlocks, fn b =>
                  let
                    val bSym = Vector.sub (blocks, b)
                    val bStart = #bStart bSym
                    val bSize = #bSize bSym
                    val usedSoFar = !nnzLRef + !nnzURef
                  in
                    if bSize = 1 then
                      let
                        val () =
                          if IntInf.> (IntInf.fromInt (usedSoFar + 2), IntInf.fromInt maxFactorNnz) then
                            E.fail E.FillLimitExceeded
                              ("SparseLu: factor nnz exceeds maxFactorNnz " ^ Int.toString maxFactorNnz)
                          else ()
                        val src = #singletonSrcIdx bSym
                        val rawV = if src < 0 then 0.0 else RealVector.sub (aRv, src)
                        val v =
                          if not hasScaling then rawV
                          else RealVector.sub (dr, Vector.sub (pBtf, bStart)) * rawV
                               * RealVector.sub (dc, Vector.sub (qBtf, bStart))
                      in
                        if Real.== (v, 0.0) orelse not (Real.isFinite v) then
                          E.fail E.SingularMatrix
                            ("SparseLu: zero pivot in 1x1 BTF block " ^ Int.toString b)
                        else
                          (nnzLRef := !nnzLRef + 1;
                           nnzURef := !nnzURef + 1;
                           if v < 0.0 then sgnRef := ~(!sgnRef) else ();
                           logAbsRef := !logAbsRef + Math.ln (Real.abs v);
                           SingletonReal v)
                      end
                    else
                      let
                        val bCp = #bCp bSym
                        val bRi = #bRi bSym
                        val bSrc = #bSrcIdx bSym
                        val bNnz = Vector.length bRi
                        val bArr = RealArray.array (bNnz, 0.0)
                        fun fillB c =
                          if c >= bSize then ()
                          else
                            let
                              val s = Vector.sub (bCp, c)
                              val e = Vector.sub (bCp, c + 1)
                              val dcj = if hasScaling then RealVector.sub (dc, Vector.sub (qBtf, bStart + c)) else 1.0
                              fun step p =
                                if p >= e then ()
                                else
                                  let
                                    val r = Vector.sub (bRi, p)
                                    val rawV = RealVector.sub (aRv, Vector.sub (bSrc, p))
                                    val v =
                                      if not hasScaling then rawV
                                      else RealVector.sub (dr, Vector.sub (pBtf, bStart + r)) * rawV * dcj
                                  in
                                    RealArray.update (bArr, p, v);
                                    step (p + 1)
                                  end
                            in
                              step s;
                              fillB (c + 1)
                            end
                        val () = fillB 0
                        val (bf, lnz, unz, blkLog) =
                          factorBlockReal (bSym, RealArray.vector bArr, #pivTol opts, maxFactorNnz, usedSoFar)
                        val () =
                          case bf of
                            BlockReal {pPerm, qPerm, uDiag, ...} =>
                              let
                                val ps = ref (permSign pPerm * permSign qPerm)
                                fun chk k =
                                  if k >= bSize then ()
                                  else (if RealVector.sub (uDiag, k) < 0.0 then ps := ~(!ps) else (); chk (k + 1))
                              in
                                chk 0;
                                sgnRef := !sgnRef * !ps
                              end
                          | _ => ()
                      in
                        nnzLRef := !nnzLRef + lnz;
                        nnzURef := !nnzURef + unz;
                        logAbsRef := !logAbsRef + blkLog;
                        bf
                      end
                  end)
              in
                {
                  sym = sym,
                  aVal = aVal,
                  dr = dr,
                  dc = dc,
                  hasScaling = hasScaling,
                  blockFacs = blockFacs,
                  uOffVal = RealVals uOffScaled,
                  nnzL = !nnzLRef,
                  nnzU = !nnzURef,
                  signRe = Real.fromInt (!sgnRef),
                  signIm = 0.0,
                  logabsdet = !logAbsRef
                }
              end
          | CpxVals (aRe, aIm) =>
              let
                val uOffReArr = RealArray.array (uOffNnz, 0.0)
                val uOffImArr = RealArray.array (uOffNnz, 0.0)
                fun fillUOff pr =
                  if pr >= n then ()
                  else
                    let
                      val s = Vector.sub (uOffRp, pr)
                      val e = Vector.sub (uOffRp, pr + 1)
                      val dri = if hasScaling then RealVector.sub (dr, Vector.sub (pBtf, pr)) else 1.0
                      fun step p =
                        if p >= e then ()
                        else
                          let
                            val src = Vector.sub (uOffSrc, p)
                            val sc =
                              if not hasScaling then 1.0
                              else dri * RealVector.sub (dc, Vector.sub (qBtf, Vector.sub (uOffCi, p)))
                          in
                            RealArray.update (uOffReArr, p, sc * RealVector.sub (aRe, src));
                            RealArray.update (uOffImArr, p, sc * RealVector.sub (aIm, src));
                            step (p + 1)
                          end
                    in
                      step s;
                      fillUOff (pr + 1)
                    end
                val () = fillUOff 0

                val nnzLRef = ref 0
                val nnzURef = ref 0
                val sgnRRef = ref (Real.fromInt btfSign)
                val sgnIRef = ref 0.0
                val logAbsRef = ref scaleLogCorr

                val blockFacs = Vector.tabulate (numBlocks, fn b =>
                  let
                    val bSym = Vector.sub (blocks, b)
                    val bStart = #bStart bSym
                    val bSize = #bSize bSym
                    val usedSoFar = !nnzLRef + !nnzURef
                  in
                    if bSize = 1 then
                      let
                        val () =
                          if IntInf.> (IntInf.fromInt (usedSoFar + 2), IntInf.fromInt maxFactorNnz) then
                            E.fail E.FillLimitExceeded
                              ("SparseLu: factor nnz exceeds maxFactorNnz " ^ Int.toString maxFactorNnz)
                          else ()
                        val src = #singletonSrcIdx bSym
                        val (rawR, rawI) =
                          if src < 0 then (0.0, 0.0)
                          else (RealVector.sub (aRe, src), RealVector.sub (aIm, src))
                        val sc =
                          if not hasScaling then 1.0
                          else RealVector.sub (dr, Vector.sub (pBtf, bStart))
                               * RealVector.sub (dc, Vector.sub (qBtf, bStart))
                        val vr = sc * rawR
                        val vi = sc * rawI
                        val mag = hypot (vr, vi)
                      in
                        if Real.== (mag, 0.0) orelse not (Real.isFinite mag) then
                          E.fail E.SingularMatrix
                            ("SparseLu: zero pivot in 1x1 BTF block " ^ Int.toString b)
                        else
                          let
                            val ur = vr / mag
                            val ui = vi / mag
                            val sr = !sgnRRef
                            val si = !sgnIRef
                            val nr = sr * ur - si * ui
                            val ni = sr * ui + si * ur
                            val nm = hypot (nr, ni)
                          in
                            nnzLRef := !nnzLRef + 1;
                            nnzURef := !nnzURef + 1;
                            sgnRRef := nr / nm;
                            sgnIRef := ni / nm;
                            logAbsRef := !logAbsRef + Math.ln mag;
                            SingletonCpx (vr, vi)
                          end
                      end
                    else
                      let
                        val bCp = #bCp bSym
                        val bRi = #bRi bSym
                        val bSrc = #bSrcIdx bSym
                        val bNnz = Vector.length bRi
                        val bReArr = RealArray.array (bNnz, 0.0)
                        val bImArr = RealArray.array (bNnz, 0.0)
                        fun fillB c =
                          if c >= bSize then ()
                          else
                            let
                              val s = Vector.sub (bCp, c)
                              val e = Vector.sub (bCp, c + 1)
                              val dcj = if hasScaling then RealVector.sub (dc, Vector.sub (qBtf, bStart + c)) else 1.0
                              fun step p =
                                if p >= e then ()
                                else
                                  let
                                    val r = Vector.sub (bRi, p)
                                    val src = Vector.sub (bSrc, p)
                                    val sc =
                                      if not hasScaling then 1.0
                                      else RealVector.sub (dr, Vector.sub (pBtf, bStart + r)) * dcj
                                  in
                                    RealArray.update (bReArr, p, sc * RealVector.sub (aRe, src));
                                    RealArray.update (bImArr, p, sc * RealVector.sub (aIm, src));
                                    step (p + 1)
                                  end
                            in
                              step s;
                              fillB (c + 1)
                            end
                        val () = fillB 0
                        val (bf, lnz, unz, bSr, bSi, blkLog) =
                          factorBlockCpx (bSym, RealArray.vector bReArr, RealArray.vector bImArr,
                                          #pivTol opts, maxFactorNnz, usedSoFar)
                        val sr = !sgnRRef
                        val si = !sgnIRef
                        val nr = sr * bSr - si * bSi
                        val ni = sr * bSi + si * bSr
                        val nm = hypot (nr, ni)
                      in
                        nnzLRef := !nnzLRef + lnz;
                        nnzURef := !nnzURef + unz;
                        sgnRRef := nr / nm;
                        sgnIRef := ni / nm;
                        logAbsRef := !logAbsRef + blkLog;
                        bf
                      end
                  end)
              in
                {
                  sym = sym,
                  aVal = aVal,
                  dr = dr,
                  dc = dc,
                  hasScaling = hasScaling,
                  blockFacs = blockFacs,
                  uOffVal = CpxVals (RealArray.vector uOffReArr, RealArray.vector uOffImArr),
                  nnzL = !nnzLRef,
                  nnzU = !nnzURef,
                  signRe = !sgnRRef,
                  signIm = !sgnIRef,
                  logabsdet = !logAbsRef
                }
              end
        end
    end

  fun factorize (sym : 'a symbolic, a : 'a M.t) : 'a factor =
    let
      val (csr, vals) = checkPatternAndExtract (sym, a, "SparseLu.factorize")
    in
      factorizeNumeric (sym, csr, vals)
    end

  fun refactor (fac : 'a factor, a : 'a M.t) : 'a factor =
    let
      val sym = #sym fac
      val (csr, vals) = checkPatternAndExtract (sym, a, "SparseLu.refactor")
    in
      factorizeNumeric (sym, csr, vals)
    end

  (* ---- Triangular & BTF Block Back-Substitution Kernels ---- *)

  datatype solve_mode = ModeNormal | ModeTrans | ModeConjTrans

  fun solveBlockReal (bf : block_fac, mode : solve_mode, w : RealArray.array, off : int,
                      xOut : RealArray.array, tmpZ : RealArray.array) : unit =
    case bf of
      SingletonReal d =>
        RealArray.update (xOut, off, RealArray.sub (w, off) / d)
    | BlockReal {bSize, pPerm, qPerm, lCp, lRi, lVal, uCp, uRi, uVal, uDiag} =>
        (case mode of
           ModeNormal =>
             let
               fun permIn k =
                 if k >= bSize then ()
                 else (RealArray.update (tmpZ, k, RealArray.sub (w, off + Vector.sub (pPerm, k)));
                       permIn (k + 1))
               val () = permIn 0
               (* Forward solve L z = tmpZ *)
               fun fwdL k =
                 if k >= bSize then ()
                 else
                   let
                     val zk = RealArray.sub (tmpZ, k)
                     val ls = Vector.sub (lCp, k)
                     val le = Vector.sub (lCp, k + 1)
                     fun step p =
                       if p >= le then ()
                       else
                         let val r = Vector.sub (lRi, p)
                         in
                           if r > k then
                             RealArray.update (tmpZ, r, RealArray.sub (tmpZ, r) - RealVector.sub (lVal, p) * zk)
                           else ();
                           step (p + 1)
                         end
                   in
                     step ls;
                     fwdL (k + 1)
                   end
               val () = fwdL 0
               (* Backward solve U v = tmpZ *)
               fun bwdU k =
                 if k < 0 then ()
                 else
                   let
                     val vk = RealArray.sub (tmpZ, k) / RealVector.sub (uDiag, k)
                     val () = RealArray.update (tmpZ, k, vk)
                     val us = Vector.sub (uCp, k)
                     val ue = Vector.sub (uCp, k + 1)
                     fun step p =
                       if p >= ue then ()
                       else
                         let val r = Vector.sub (uRi, p)
                         in
                           if r < k then
                             RealArray.update (tmpZ, r, RealArray.sub (tmpZ, r) - RealVector.sub (uVal, p) * vk)
                           else ();
                           step (p + 1)
                         end
                   in
                     step us;
                     bwdU (k - 1)
                   end
               val () = bwdU (bSize - 1)
               fun permOut k =
                 if k >= bSize then ()
                 else (RealArray.update (xOut, off + Vector.sub (qPerm, k), RealArray.sub (tmpZ, k));
                       permOut (k + 1))
             in
               permOut 0
             end
         | _ =>
             let
               fun permIn k =
                 if k >= bSize then ()
                 else (RealArray.update (tmpZ, k, RealArray.sub (w, off + Vector.sub (qPerm, k)));
                       permIn (k + 1))
               val () = permIn 0
               (* Forward solve U^T v = tmpZ *)
               fun fwdUT k =
                 if k >= bSize then ()
                 else
                   let
                     val us = Vector.sub (uCp, k)
                     val ue = Vector.sub (uCp, k + 1)
                     fun dot (p, acc) =
                       if p >= ue then acc
                       else
                         let val r = Vector.sub (uRi, p)
                         in
                           if r < k then
                             dot (p + 1, acc - RealVector.sub (uVal, p) * RealArray.sub (tmpZ, r))
                           else dot (p + 1, acc)
                         end
                     val s = dot (us, RealArray.sub (tmpZ, k))
                   in
                     RealArray.update (tmpZ, k, s / RealVector.sub (uDiag, k));
                     fwdUT (k + 1)
                   end
               val () = fwdUT 0
               (* Backward solve L^T z = tmpZ *)
               fun bwdLT k =
                 if k < 0 then ()
                 else
                   let
                     val ls = Vector.sub (lCp, k)
                     val le = Vector.sub (lCp, k + 1)
                     fun dot (p, acc) =
                       if p >= le then acc
                       else
                         let val r = Vector.sub (lRi, p)
                         in
                           if r > k then
                             dot (p + 1, acc - RealVector.sub (lVal, p) * RealArray.sub (tmpZ, r))
                           else dot (p + 1, acc)
                         end
                   in
                     RealArray.update (tmpZ, k, dot (ls, RealArray.sub (tmpZ, k)));
                     bwdLT (k - 1)
                   end
               val () = bwdLT (bSize - 1)
               fun permOut k =
                 if k >= bSize then ()
                 else (RealArray.update (xOut, off + Vector.sub (pPerm, k), RealArray.sub (tmpZ, k));
                       permOut (k + 1))
             in
               permOut 0
             end)
    | _ => E.fail E.InvalidDtype "internal dtype mismatch in solveBlockReal"

  fun solveBlockCpx (bf : block_fac, mode : solve_mode,
                     wRe : RealArray.array, wIm : RealArray.array, off : int,
                     xReOut : RealArray.array, xImOut : RealArray.array,
                     tmpRe : RealArray.array, tmpIm : RealArray.array) : unit =
    case bf of
      SingletonCpx (dr, di) =>
        let
          val wr = RealArray.sub (wRe, off)
          val wi = RealArray.sub (wIm, off)
          val diEff = case mode of ModeConjTrans => ~di | _ => di
          val (xr, xi) = cDiv (wr, wi, dr, diEff)
        in
          RealArray.update (xReOut, off, xr);
          RealArray.update (xImOut, off, xi)
        end
    | BlockCpx {bSize, pPerm, qPerm, lCp, lRi, lRe, lIm, uCp, uRi, uRe, uIm, uDiagRe, uDiagIm} =>
        (case mode of
           ModeNormal =>
             let
               fun permIn k =
                 if k >= bSize then ()
                 else
                   let val idx = off + Vector.sub (pPerm, k)
                   in
                     RealArray.update (tmpRe, k, RealArray.sub (wRe, idx));
                     RealArray.update (tmpIm, k, RealArray.sub (wIm, idx));
                     permIn (k + 1)
                   end
               val () = permIn 0
               fun fwdL k =
                 if k >= bSize then ()
                 else
                   let
                     val zkr = RealArray.sub (tmpRe, k)
                     val zki = RealArray.sub (tmpIm, k)
                     val ls = Vector.sub (lCp, k)
                     val le = Vector.sub (lCp, k + 1)
                     fun step p =
                       if p >= le then ()
                       else
                         let val r = Vector.sub (lRi, p)
                         in
                           if r > k then
                             let
                               val lr = RealVector.sub (lRe, p)
                               val li = RealVector.sub (lIm, p)
                             in
                               RealArray.update (tmpRe, r, RealArray.sub (tmpRe, r) - (lr * zkr - li * zki));
                               RealArray.update (tmpIm, r, RealArray.sub (tmpIm, r) - (lr * zki + li * zkr))
                             end
                           else ();
                           step (p + 1)
                         end
                   in
                     step ls;
                     fwdL (k + 1)
                   end
               val () = fwdL 0
               fun bwdU k =
                 if k < 0 then ()
                 else
                   let
                     val (vkr, vki) = cDiv (RealArray.sub (tmpRe, k), RealArray.sub (tmpIm, k),
                                            RealVector.sub (uDiagRe, k), RealVector.sub (uDiagIm, k))
                     val () = RealArray.update (tmpRe, k, vkr)
                     val () = RealArray.update (tmpIm, k, vki)
                     val us = Vector.sub (uCp, k)
                     val ue = Vector.sub (uCp, k + 1)
                     fun step p =
                       if p >= ue then ()
                       else
                         let val r = Vector.sub (uRi, p)
                         in
                           if r < k then
                             let
                               val ur = RealVector.sub (uRe, p)
                               val ui = RealVector.sub (uIm, p)
                             in
                               RealArray.update (tmpRe, r, RealArray.sub (tmpRe, r) - (ur * vkr - ui * vki));
                               RealArray.update (tmpIm, r, RealArray.sub (tmpIm, r) - (ur * vki + ui * vkr))
                             end
                           else ();
                           step (p + 1)
                         end
                   in
                     step us;
                     bwdU (k - 1)
                   end
               val () = bwdU (bSize - 1)
               fun permOut k =
                 if k >= bSize then ()
                 else
                   let val idx = off + Vector.sub (qPerm, k)
                   in
                     RealArray.update (xReOut, idx, RealArray.sub (tmpRe, k));
                     RealArray.update (xImOut, idx, RealArray.sub (tmpIm, k));
                     permOut (k + 1)
                   end
             in
               permOut 0
             end
         | _ =>
             let
               val conjSign = case mode of ModeConjTrans => ~1.0 | _ => 1.0
               fun permIn k =
                 if k >= bSize then ()
                 else
                   let val idx = off + Vector.sub (qPerm, k)
                   in
                     RealArray.update (tmpRe, k, RealArray.sub (wRe, idx));
                     RealArray.update (tmpIm, k, RealArray.sub (wIm, idx));
                     permIn (k + 1)
                   end
               val () = permIn 0
               fun fwdUT k =
                 if k >= bSize then ()
                 else
                   let
                     val us = Vector.sub (uCp, k)
                     val ue = Vector.sub (uCp, k + 1)
                     fun dot (p, ar, ai) =
                       if p >= ue then (ar, ai)
                       else
                         let val r = Vector.sub (uRi, p)
                         in
                           if r < k then
                             let
                               val ur = RealVector.sub (uRe, p)
                               val ui = conjSign * RealVector.sub (uIm, p)
                               val vr = RealArray.sub (tmpRe, r)
                               val vi = RealArray.sub (tmpIm, r)
                             in
                               dot (p + 1, ar - (ur * vr - ui * vi), ai - (ur * vi + ui * vr))
                             end
                           else dot (p + 1, ar, ai)
                         end
                     val (sr, si) = dot (us, RealArray.sub (tmpRe, k), RealArray.sub (tmpIm, k))
                     val (vr, vi) = cDiv (sr, si,
                                          RealVector.sub (uDiagRe, k),
                                          conjSign * RealVector.sub (uDiagIm, k))
                   in
                     RealArray.update (tmpRe, k, vr);
                     RealArray.update (tmpIm, k, vi);
                     fwdUT (k + 1)
                   end
               val () = fwdUT 0
               fun bwdLT k =
                 if k < 0 then ()
                 else
                   let
                     val ls = Vector.sub (lCp, k)
                     val le = Vector.sub (lCp, k + 1)
                     fun dot (p, ar, ai) =
                       if p >= le then (ar, ai)
                       else
                         let val r = Vector.sub (lRi, p)
                         in
                           if r > k then
                             let
                               val lr = RealVector.sub (lRe, p)
                               val li = conjSign * RealVector.sub (lIm, p)
                               val zr = RealArray.sub (tmpRe, r)
                               val zi = RealArray.sub (tmpIm, r)
                             in
                               dot (p + 1, ar - (lr * zr - li * zi), ai - (lr * zi + li * zr))
                             end
                           else dot (p + 1, ar, ai)
                         end
                     val (sr, si) = dot (ls, RealArray.sub (tmpRe, k), RealArray.sub (tmpIm, k))
                   in
                     RealArray.update (tmpRe, k, sr);
                     RealArray.update (tmpIm, k, si);
                     bwdLT (k - 1)
                   end
               val () = bwdLT (bSize - 1)
               fun permOut k =
                 if k >= bSize then ()
                 else
                   let val idx = off + Vector.sub (pPerm, k)
                   in
                     RealArray.update (xReOut, idx, RealArray.sub (tmpRe, k));
                     RealArray.update (xImOut, idx, RealArray.sub (tmpIm, k));
                     permOut (k + 1)
                   end
             in
               permOut 0
             end)
    | _ => E.fail E.InvalidDtype "internal dtype mismatch in solveBlockCpx"

  fun solveOnceReal (fac : 'a factor, mode : solve_mode, bArr : RealArray.array, xOut : RealArray.array,
                     w : RealArray.array, xHat : RealArray.array, tmpZ : RealArray.array) : unit =
    let
      val sym = #sym fac
      val n = #n sym
      val pBtf = #btfRowPerm sym
      val qBtf = #btfColPerm sym
      val blocks = #blocks sym
      val blockFacs = #blockFacs fac
      val numBlocks = Vector.length blocks
      val uOffRp = #uOffRowPtr sym
      val uOffCi = #uOffColIdx sym
      val uOffRv =
        case #uOffVal fac of
          RealVals rv => rv
        | _ => E.fail E.InvalidDtype "internal dtype mismatch in solveOnceReal"
      val dr = #dr fac
      val dc = #dc fac
      val hasScaling = #hasScaling fac
    in
      case mode of
        ModeNormal =>
          let
            fun load i =
              if i >= n then ()
              else
                let
                  val origR = Vector.sub (pBtf, i)
                  val v = RealArray.sub (bArr, origR)
                in
                  RealArray.update (w, i, if hasScaling then RealVector.sub (dr, origR) * v else v);
                  load (i + 1)
                end
            val () = load 0
            fun loopB b =
              if b < 0 then ()
              else
                let
                  val bSym = Vector.sub (blocks, b)
                  val bf = Vector.sub (blockFacs, b)
                  val bStart = #bStart bSym
                  val bSize = #bSize bSym
                  val bEnd = bStart + bSize
                  fun subOff pr =
                    if pr >= bEnd then ()
                    else
                      let
                        val s = Vector.sub (uOffRp, pr)
                        val e = Vector.sub (uOffRp, pr + 1)
                        fun dot (p, acc) =
                          if p >= e then acc
                          else
                            let val pc = Vector.sub (uOffCi, p)
                            in dot (p + 1, acc - RealVector.sub (uOffRv, p) * RealArray.sub (xHat, pc)) end
                      in
                        RealArray.update (w, pr, dot (s, RealArray.sub (w, pr)));
                        subOff (pr + 1)
                      end
                  val () = subOff bStart
                  val () = solveBlockReal (bf, ModeNormal, w, bStart, xHat, tmpZ)
                in
                  loopB (b - 1)
                end
            val () = loopB (numBlocks - 1)
            fun store i =
              if i >= n then ()
              else
                let
                  val origC = Vector.sub (qBtf, i)
                  val v = RealArray.sub (xHat, i)
                in
                  RealArray.update (xOut, origC, if hasScaling then RealVector.sub (dc, origC) * v else v);
                  store (i + 1)
                end
          in
            store 0
          end
      | _ =>
          let
            fun load i =
              if i >= n then ()
              else
                let
                  val origC = Vector.sub (qBtf, i)
                  val v = RealArray.sub (bArr, origC)
                in
                  RealArray.update (w, i, if hasScaling then RealVector.sub (dc, origC) * v else v);
                  load (i + 1)
                end
            val () = load 0
            fun loopB b =
              if b >= numBlocks then ()
              else
                let
                  val bSym = Vector.sub (blocks, b)
                  val bf = Vector.sub (blockFacs, b)
                  val bStart = #bStart bSym
                  val bSize = #bSize bSym
                  val bEnd = bStart + bSize
                  val () = solveBlockReal (bf, mode, w, bStart, xHat, tmpZ)
                  fun pushOff pr =
                    if pr >= bEnd then ()
                    else
                      let
                        val xPr = RealArray.sub (xHat, pr)
                        val s = Vector.sub (uOffRp, pr)
                        val e = Vector.sub (uOffRp, pr + 1)
                        fun step p =
                          if p >= e then ()
                          else
                            let val pc = Vector.sub (uOffCi, p)
                            in
                              RealArray.update (w, pc,
                                RealArray.sub (w, pc) - RealVector.sub (uOffRv, p) * xPr);
                              step (p + 1)
                            end
                      in
                        step s;
                        pushOff (pr + 1)
                      end
                  val () = pushOff bStart
                in
                  loopB (b + 1)
                end
            val () = loopB 0
            fun store i =
              if i >= n then ()
              else
                let
                  val origR = Vector.sub (pBtf, i)
                  val v = RealArray.sub (xHat, i)
                in
                  RealArray.update (xOut, origR, if hasScaling then RealVector.sub (dr, origR) * v else v);
                  store (i + 1)
                end
          in
            store 0
          end
    end

  fun solveOnceCpx (fac : 'a factor, mode : solve_mode,
                    bRe : RealArray.array, bIm : RealArray.array,
                    xReOut : RealArray.array, xImOut : RealArray.array,
                    wRe : RealArray.array, wIm : RealArray.array,
                    xHatRe : RealArray.array, xHatIm : RealArray.array,
                    tmpRe : RealArray.array, tmpIm : RealArray.array) : unit =
    let
      val sym = #sym fac
      val n = #n sym
      val pBtf = #btfRowPerm sym
      val qBtf = #btfColPerm sym
      val blocks = #blocks sym
      val blockFacs = #blockFacs fac
      val numBlocks = Vector.length blocks
      val uOffRp = #uOffRowPtr sym
      val uOffCi = #uOffColIdx sym
      val (uOffRe, uOffIm) =
        case #uOffVal fac of
          CpxVals p => p
        | _ => E.fail E.InvalidDtype "internal dtype mismatch in solveOnceCpx"
      val dr = #dr fac
      val dc = #dc fac
      val hasScaling = #hasScaling fac
    in
      case mode of
        ModeNormal =>
          let
            fun load i =
              if i >= n then ()
              else
                let
                  val origR = Vector.sub (pBtf, i)
                  val sc = if hasScaling then RealVector.sub (dr, origR) else 1.0
                in
                  RealArray.update (wRe, i, sc * RealArray.sub (bRe, origR));
                  RealArray.update (wIm, i, sc * RealArray.sub (bIm, origR));
                  load (i + 1)
                end
            val () = load 0
            fun loopB b =
              if b < 0 then ()
              else
                let
                  val bSym = Vector.sub (blocks, b)
                  val bf = Vector.sub (blockFacs, b)
                  val bStart = #bStart bSym
                  val bSize = #bSize bSym
                  val bEnd = bStart + bSize
                  fun subOff pr =
                    if pr >= bEnd then ()
                    else
                      let
                        val s = Vector.sub (uOffRp, pr)
                        val e = Vector.sub (uOffRp, pr + 1)
                        fun dot (p, ar, ai) =
                          if p >= e then (ar, ai)
                          else
                            let
                              val pc = Vector.sub (uOffCi, p)
                              val ur = RealVector.sub (uOffRe, p)
                              val ui = RealVector.sub (uOffIm, p)
                              val xr = RealArray.sub (xHatRe, pc)
                              val xi = RealArray.sub (xHatIm, pc)
                            in
                              dot (p + 1, ar - (ur * xr - ui * xi), ai - (ur * xi + ui * xr))
                            end
                        val (nr, ni) = dot (s, RealArray.sub (wRe, pr), RealArray.sub (wIm, pr))
                      in
                        RealArray.update (wRe, pr, nr);
                        RealArray.update (wIm, pr, ni);
                        subOff (pr + 1)
                      end
                  val () = subOff bStart
                  val () = solveBlockCpx (bf, ModeNormal, wRe, wIm, bStart, xHatRe, xHatIm, tmpRe, tmpIm)
                in
                  loopB (b - 1)
                end
            val () = loopB (numBlocks - 1)
            fun store i =
              if i >= n then ()
              else
                let
                  val origC = Vector.sub (qBtf, i)
                  val sc = if hasScaling then RealVector.sub (dc, origC) else 1.0
                in
                  RealArray.update (xReOut, origC, sc * RealArray.sub (xHatRe, i));
                  RealArray.update (xImOut, origC, sc * RealArray.sub (xHatIm, i));
                  store (i + 1)
                end
          in
            store 0
          end
      | _ =>
          let
            val conjSign = case mode of ModeConjTrans => ~1.0 | _ => 1.0
            fun load i =
              if i >= n then ()
              else
                let
                  val origC = Vector.sub (qBtf, i)
                  val sc = if hasScaling then RealVector.sub (dc, origC) else 1.0
                in
                  RealArray.update (wRe, i, sc * RealArray.sub (bRe, origC));
                  RealArray.update (wIm, i, sc * RealArray.sub (bIm, origC));
                  load (i + 1)
                end
            val () = load 0
            fun loopB b =
              if b >= numBlocks then ()
              else
                let
                  val bSym = Vector.sub (blocks, b)
                  val bf = Vector.sub (blockFacs, b)
                  val bStart = #bStart bSym
                  val bSize = #bSize bSym
                  val bEnd = bStart + bSize
                  val () = solveBlockCpx (bf, mode, wRe, wIm, bStart, xHatRe, xHatIm, tmpRe, tmpIm)
                  fun pushOff pr =
                    if pr >= bEnd then ()
                    else
                      let
                        val xPrR = RealArray.sub (xHatRe, pr)
                        val xPrI = RealArray.sub (xHatIm, pr)
                        val s = Vector.sub (uOffRp, pr)
                        val e = Vector.sub (uOffRp, pr + 1)
                        fun step p =
                          if p >= e then ()
                          else
                            let
                              val pc = Vector.sub (uOffCi, p)
                              val ur = RealVector.sub (uOffRe, p)
                              val ui = conjSign * RealVector.sub (uOffIm, p)
                            in
                              RealArray.update (wRe, pc,
                                RealArray.sub (wRe, pc) - (ur * xPrR - ui * xPrI));
                              RealArray.update (wIm, pc,
                                RealArray.sub (wIm, pc) - (ur * xPrI + ui * xPrR));
                              step (p + 1)
                            end
                      in
                        step s;
                        pushOff (pr + 1)
                      end
                  val () = pushOff bStart
                in
                  loopB (b + 1)
                end
            val () = loopB 0
            fun store i =
              if i >= n then ()
              else
                let
                  val origR = Vector.sub (pBtf, i)
                  val sc = if hasScaling then RealVector.sub (dr, origR) else 1.0
                in
                  RealArray.update (xReOut, origR, sc * RealArray.sub (xHatRe, i));
                  RealArray.update (xImOut, origR, sc * RealArray.sub (xHatIm, i));
                  store (i + 1)
                end
          in
            store 0
          end
    end

  (* ---- Iterative Refinement & Residual Computation ---- *)

  fun residualReal (fac : 'a factor, mode : solve_mode,
                    bArr : RealArray.array, xArr : RealArray.array, rOut : RealArray.array) : real =
    let
      val sym = #sym fac
      val n = #n sym
      val rp = #patRowPtr sym
      val ci = #patColIdx sym
      val aRv =
        case #aVal fac of
          RealVals rv => rv
        | _ => E.fail E.InvalidDtype "internal dtype mismatch in residualReal"
    in
      case mode of
        ModeNormal =>
          let
            fun loopR (r, maxRes) =
              if r >= n then maxRes
              else
                let
                  val s = Vector.sub (rp, r)
                  val e = Vector.sub (rp, r + 1)
                  fun dot (p, acc) =
                    if p >= e then acc
                    else dot (p + 1, acc + RealVector.sub (aRv, p) * RealArray.sub (xArr, Vector.sub (ci, p)))
                  val res = RealArray.sub (bArr, r) - dot (s, 0.0)
                in
                  RealArray.update (rOut, r, res);
                  loopR (r + 1, Real.max (maxRes, Real.abs res))
                end
          in
            loopR (0, 0.0)
          end
      | _ =>
          let
            fun init i =
              if i >= n then ()
              else (RealArray.update (rOut, i, RealArray.sub (bArr, i)); init (i + 1))
            val () = init 0
            fun loopR r =
              if r >= n then ()
              else
                let
                  val xr = RealArray.sub (xArr, r)
                  val s = Vector.sub (rp, r)
                  val e = Vector.sub (rp, r + 1)
                  fun axpy p =
                    if p >= e then ()
                    else
                      let val c = Vector.sub (ci, p)
                      in
                        RealArray.update (rOut, c,
                          RealArray.sub (rOut, c) - RealVector.sub (aRv, p) * xr);
                        axpy (p + 1)
                      end
                in
                  axpy s;
                  loopR (r + 1)
                end
            val () = loopR 0
            fun maxR (i, mx) =
              if i >= n then mx
              else maxR (i + 1, Real.max (mx, Real.abs (RealArray.sub (rOut, i))))
          in
            maxR (0, 0.0)
          end
    end

  fun residualCpx (fac : 'a factor, mode : solve_mode,
                   bRe : RealArray.array, bIm : RealArray.array,
                   xRe : RealArray.array, xIm : RealArray.array,
                   rReOut : RealArray.array, rImOut : RealArray.array) : real =
    let
      val sym = #sym fac
      val n = #n sym
      val rp = #patRowPtr sym
      val ci = #patColIdx sym
      val (aRe, aIm) =
        case #aVal fac of
          CpxVals p => p
        | _ => E.fail E.InvalidDtype "internal dtype mismatch in residualCpx"
      val conjSign = case mode of ModeConjTrans => ~1.0 | _ => 1.0
    in
      case mode of
        ModeNormal =>
          let
            fun loopR (r, maxRes) =
              if r >= n then maxRes
              else
                let
                  val s = Vector.sub (rp, r)
                  val e = Vector.sub (rp, r + 1)
                  fun dot (p, ar, ai) =
                    if p >= e then (ar, ai)
                    else
                      let
                        val c = Vector.sub (ci, p)
                        val vr = RealVector.sub (aRe, p)
                        val vi = RealVector.sub (aIm, p)
                        val xr = RealArray.sub (xRe, c)
                        val xi = RealArray.sub (xIm, c)
                      in
                        dot (p + 1, ar + (vr * xr - vi * xi), ai + (vr * xi + vi * xr))
                      end
                  val (axr, axi) = dot (s, 0.0, 0.0)
                  val rr = RealArray.sub (bRe, r) - axr
                  val ri = RealArray.sub (bIm, r) - axi
                in
                  RealArray.update (rReOut, r, rr);
                  RealArray.update (rImOut, r, ri);
                  loopR (r + 1, Real.max (maxRes, hypot (rr, ri)))
                end
          in
            loopR (0, 0.0)
          end
      | _ =>
          let
            fun init i =
              if i >= n then ()
              else (RealArray.update (rReOut, i, RealArray.sub (bRe, i));
                    RealArray.update (rImOut, i, RealArray.sub (bIm, i));
                    init (i + 1))
            val () = init 0
            fun loopR r =
              if r >= n then ()
              else
                let
                  val xrr = RealArray.sub (xRe, r)
                  val xri = RealArray.sub (xIm, r)
                  val s = Vector.sub (rp, r)
                  val e = Vector.sub (rp, r + 1)
                  fun axpy p =
                    if p >= e then ()
                    else
                      let
                        val c = Vector.sub (ci, p)
                        val vr = RealVector.sub (aRe, p)
                        val vi = conjSign * RealVector.sub (aIm, p)
                      in
                        RealArray.update (rReOut, c, RealArray.sub (rReOut, c) - (vr * xrr - vi * xri));
                        RealArray.update (rImOut, c, RealArray.sub (rImOut, c) - (vr * xri + vi * xrr));
                        axpy (p + 1)
                      end
                in
                  axpy s;
                  loopR (r + 1)
                end
            val () = loopR 0
            fun maxR (i, mx) =
              if i >= n then mx
              else maxR (i + 1, Real.max (mx, hypot (RealArray.sub (rReOut, i), RealArray.sub (rImOut, i))))
          in
            maxR (0, 0.0)
          end
    end

  fun solveRefinedReal (fac : 'a factor, mode : solve_mode, bArr : RealArray.array, xOut : RealArray.array,
                        w : RealArray.array, xHat : RealArray.array, tmpZ : RealArray.array,
                        rBuf : RealArray.array, dxBuf : RealArray.array, xCand : RealArray.array) : unit =
    let
      val sym = #sym fac
      val n = #n sym
      val steps = #refineSteps (#opts sym)
      val () = solveOnceReal (fac, mode, bArr, xOut, w, xHat, tmpZ)
    in
      if steps = 0 orelse n = 0 then ()
      else
        let
          fun loop (it, prevRes) =
            if it >= steps then ()
            else
              let
                val resNorm =
                  if it = 0 then residualReal (fac, mode, bArr, xOut, rBuf)
                  else prevRes
              in
                if Real.== (resNorm, 0.0) orelse not (Real.isFinite resNorm) then ()
                else
                  let
                    val () = solveOnceReal (fac, mode, rBuf, dxBuf, w, xHat, tmpZ)
                    fun addCand (i, allFin) =
                      if i >= n then allFin
                      else
                        let val v = RealArray.sub (xOut, i) + RealArray.sub (dxBuf, i)
                        in
                          RealArray.update (xCand, i, v);
                          addCand (i + 1, allFin andalso Real.isFinite v)
                        end
                  in
                    if not (addCand (0, true)) then ()
                    else
                      let
                        val newRes = residualReal (fac, mode, bArr, xCand, rBuf)
                      in
                        if Real.isFinite newRes andalso newRes < resNorm then
                          let
                            fun cp i =
                              if i >= n then ()
                              else (RealArray.update (xOut, i, RealArray.sub (xCand, i)); cp (i + 1))
                          in
                            cp 0;
                            loop (it + 1, newRes)
                          end
                        else ()
                      end
                  end
              end
        in
          loop (0, Real.posInf)
        end
    end

  fun solveRefinedCpx (fac : 'a factor, mode : solve_mode,
                       bRe : RealArray.array, bIm : RealArray.array,
                       xReOut : RealArray.array, xImOut : RealArray.array,
                       wRe : RealArray.array, wIm : RealArray.array,
                       xHatRe : RealArray.array, xHatIm : RealArray.array,
                       tmpRe : RealArray.array, tmpIm : RealArray.array,
                       rReBuf : RealArray.array, rImBuf : RealArray.array,
                       dxReBuf : RealArray.array, dxImBuf : RealArray.array,
                       xCandRe : RealArray.array, xCandIm : RealArray.array) : unit =
    let
      val sym = #sym fac
      val n = #n sym
      val steps = #refineSteps (#opts sym)
      val () = solveOnceCpx (fac, mode, bRe, bIm, xReOut, xImOut, wRe, wIm, xHatRe, xHatIm, tmpRe, tmpIm)
    in
      if steps = 0 orelse n = 0 then ()
      else
        let
          fun loop (it, prevRes) =
            if it >= steps then ()
            else
              let
                val resNorm =
                  if it = 0 then residualCpx (fac, mode, bRe, bIm, xReOut, xImOut, rReBuf, rImBuf)
                  else prevRes
              in
                if Real.== (resNorm, 0.0) orelse not (Real.isFinite resNorm) then ()
                else
                  let
                    val () = solveOnceCpx (fac, mode, rReBuf, rImBuf, dxReBuf, dxImBuf,
                                           wRe, wIm, xHatRe, xHatIm, tmpRe, tmpIm)
                    fun addCand (i, allFin) =
                      if i >= n then allFin
                      else
                        let
                          val vr = RealArray.sub (xReOut, i) + RealArray.sub (dxReBuf, i)
                          val vi = RealArray.sub (xImOut, i) + RealArray.sub (dxImBuf, i)
                        in
                          RealArray.update (xCandRe, i, vr);
                          RealArray.update (xCandIm, i, vi);
                          addCand (i + 1, allFin andalso Real.isFinite vr andalso Real.isFinite vi)
                        end
                  in
                    if not (addCand (0, true)) then ()
                    else
                      let
                        val newRes = residualCpx (fac, mode, bRe, bIm, xCandRe, xCandIm, rReBuf, rImBuf)
                      in
                        if Real.isFinite newRes andalso newRes < resNorm then
                          let
                            fun cp i =
                              if i >= n then ()
                              else (RealArray.update (xReOut, i, RealArray.sub (xCandRe, i));
                                    RealArray.update (xImOut, i, RealArray.sub (xCandIm, i));
                                    cp (i + 1))
                          in
                            cp 0;
                            loop (it + 1, newRes)
                          end
                        else ()
                      end
                  end
              end
        in
          loop (0, Real.posInf)
        end
    end

  (* ---- Public Solve Interfaces ---- *)

  fun checkFiniteTensor (t : 'a T.t, who : string) : unit =
    let
      val fin = T.all {axes = NONE, keepdims = false} (T.isFinite t)
    in
      if T.item fin then ()
      else E.fail E.NonFiniteInput (who ^ ": non-finite value in right-hand side")
    end

  fun solveInternal (fac : 'a factor, mode : solve_mode, b : 'a T.t, allow1D : bool, allow2D : bool, who : string) : 'a T.t =
    let
      val sym = #sym fac
      val dt = #dtype sym
      val n = #n sym
      val () = checkSameDtype (dt, T.dtype b, who)
      val rank = T.rank b
      val (is2D, kCols) =
        if rank = 1 andalso allow1D then
          if T.size b <> n then
            E.fail E.DimensionMismatch
              (who ^ ": expected 1-D vector of length " ^ Int.toString n
               ^ ", got " ^ Int.toString (T.size b))
          else (false, 1)
        else if rank = 2 andalso allow2D then
          case T.shape b of
            [r, k] =>
              if r <> n then
                E.fail E.DimensionMismatch
                  (who ^ ": expected " ^ Int.toString n ^ " rows, got " ^ Int.toString r)
              else (true, k)
          | _ => E.fail E.DimensionMismatch (who ^ ": invalid matrix shape")
        else
          E.fail E.DimensionMismatch
            (who ^ ": invalid rhs rank " ^ Int.toString rank)
      val () = checkFiniteTensor (b, who)
      val outShape = if is2D then [n, kCols] else [n]
    in
      if n = 0 orelse kCols = 0 then T.zeros dt outShape
      else if not (#isComplex sym) then
        let
          val bF64 =
            case DT.pack (T.contiguous b) of
              DT.F64 tf => tf
            | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous b)))
          val bRv = T.toRealVector bF64
          val outArr = RealArray.array (n * kCols, 0.0)
          val bCol = RealArray.array (n, 0.0)
          val xCol = RealArray.array (n, 0.0)
          val w = RealArray.array (n, 0.0)
          val xHat = RealArray.array (n, 0.0)
          val tmpZ = RealArray.array (n, 0.0)
          val rBuf = RealArray.array (n, 0.0)
          val dxBuf = RealArray.array (n, 0.0)
          val xCand = RealArray.array (n, 0.0)
          fun solveCol j =
            if j >= kCols then ()
            else
              let
                fun copyIn i =
                  if i >= n then ()
                  else (RealArray.update (bCol, i, RealVector.sub (bRv, i * kCols + j)); copyIn (i + 1))
                val () = copyIn 0
                val () = solveRefinedReal (fac, mode, bCol, xCol, w, xHat, tmpZ, rBuf, dxBuf, xCand)
                fun copyOut i =
                  if i >= n then ()
                  else (RealArray.update (outArr, i * kCols + j, RealArray.sub (xCol, i)); copyOut (i + 1))
              in
                copyOut 0;
                solveCol (j + 1)
              end
          val () = solveCol 0
          val resF64 = T.fromRealVector (outShape, RealArray.vector outArr)
        in
          if sameDtypeId (D.id dt, D.F64) then DT.unpackExn dt (DT.F64 resF64)
          else T.cast dt resF64
        end
      else
        let
          val bC128 =
            case DT.pack (T.contiguous b) of
              DT.C128 tc => tc
            | _ => DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.contiguous b)))
          val bCv = T.toVector bC128
          val outArr = Array.array (n * kCols, {re = 0.0, im = 0.0})
          val bRe = RealArray.array (n, 0.0)
          val bIm = RealArray.array (n, 0.0)
          val xRe = RealArray.array (n, 0.0)
          val xIm = RealArray.array (n, 0.0)
          val wRe = RealArray.array (n, 0.0)
          val wIm = RealArray.array (n, 0.0)
          val xHatRe = RealArray.array (n, 0.0)
          val xHatIm = RealArray.array (n, 0.0)
          val tmpRe = RealArray.array (n, 0.0)
          val tmpIm = RealArray.array (n, 0.0)
          val rReBuf = RealArray.array (n, 0.0)
          val rImBuf = RealArray.array (n, 0.0)
          val dxReBuf = RealArray.array (n, 0.0)
          val dxImBuf = RealArray.array (n, 0.0)
          val xCandRe = RealArray.array (n, 0.0)
          val xCandIm = RealArray.array (n, 0.0)
          fun solveCol j =
            if j >= kCols then ()
            else
              let
                fun copyIn i =
                  if i >= n then ()
                  else
                    let val {re, im} = Vector.sub (bCv, i * kCols + j)
                    in
                      RealArray.update (bRe, i, re);
                      RealArray.update (bIm, i, im);
                      copyIn (i + 1)
                    end
                val () = copyIn 0
                val () = solveRefinedCpx (fac, mode, bRe, bIm, xRe, xIm,
                                          wRe, wIm, xHatRe, xHatIm, tmpRe, tmpIm,
                                          rReBuf, rImBuf, dxReBuf, dxImBuf, xCandRe, xCandIm)
                fun copyOut i =
                  if i >= n then ()
                  else (Array.update (outArr, i * kCols + j,
                          {re = RealArray.sub (xRe, i), im = RealArray.sub (xIm, i)});
                        copyOut (i + 1))
              in
                copyOut 0;
                solveCol (j + 1)
              end
          val () = solveCol 0
          val resC128 = T.fromVector D.c128 (outShape, Array.vector outArr)
        in
          if sameDtypeId (D.id dt, D.C128) then DT.unpackExn dt (DT.C128 resC128)
          else T.cast dt resC128
        end
    end

  fun solveVec (fac : 'a factor, b : 'a T.t) : 'a T.t =
    solveInternal (fac, ModeNormal, b, true, false, "SparseLu.solveVec")

  fun solveDense (fac : 'a factor, b : 'a T.t) : 'a T.t =
    solveInternal (fac, ModeNormal, b, false, true, "SparseLu.solveDense")

  fun solveT (fac : 'a factor, b : 'a T.t) : 'a T.t =
    solveInternal (fac, ModeTrans, b, true, true, "SparseLu.solveT")

  fun solveH (fac : 'a factor, b : 'a T.t) : 'a T.t =
    solveInternal (fac, ModeConjTrans, b, true, true, "SparseLu.solveH")

  fun solve (opts : options) (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val sym = analyze opts a
      val fac = factorize (sym, a)
    in
      case T.rank b of
        1 => solveVec (fac, b)
      | 2 => solveDense (fac, b)
      | r => E.fail E.DimensionMismatch
          ("SparseLu.solve: expected 1-D or 2-D rhs tensor, got rank " ^ Int.toString r)
    end

  (* ---- Diagnostics, Determinants & Condition Estimation ---- *)

  fun nnzFactor (fac : 'a factor) : {l : int, u : int} =
    {l = #nnzL fac, u = #nnzU fac}

  fun btfBlocks (fac : 'a factor) : int =
    Vector.length (#blocks (#sym fac))

  fun slogdet (fac : 'a factor) : {sign : 'a, logabsdet : real} =
    let
      val sym = #sym fac
      val dt = #dtype sym
      val sr = #signRe fac
      val si = #signIm fac
      val signVal : 'a =
        if not (#isComplex sym) then
          let val t = T.fromRealVector ([1], RealVector.fromList [sr])
          in
            if sameDtypeId (D.id dt, D.F64) then
              T.item (DT.unpackExn dt (DT.F64 t))
            else
              T.item (T.cast dt t)
          end
        else
          let val t = T.fromVector D.c128 ([1], Vector.fromList [{re = sr, im = si}])
          in
            if sameDtypeId (D.id dt, D.C128) then
              T.item (DT.unpackExn dt (DT.C128 t))
            else
              T.item (T.cast dt t)
          end
    in
      {sign = signVal, logabsdet = #logabsdet fac}
    end

  fun condest (fac : 'a factor, a : 'a M.t) : real =
    let
      val sym = #sym fac
      val dt = #dtype sym
      val n = #n sym
      val () = checkSameDtype (dt, M.dtype a, "SparseLu.condest")
      val () =
        if M.rows a <> M.cols a then
          E.fail E.NotSquare
            ("SparseLu.condest: expected square matrix, got "
             ^ Int.toString (M.rows a) ^ " x " ^ Int.toString (M.cols a))
        else if M.rows a <> n then
          E.fail E.DimensionMismatch
            ("SparseLu.condest: matrix dimension " ^ Int.toString (M.rows a)
             ^ " does not match factor dimension " ^ Int.toString n)
        else ()
      val _ = extractSparseValuesAndCheck (M.toCsr a)
    in
      if n = 0 then 0.0
      else
        let
          val norm1A = M.norm1 a
        in
          if Real.== (norm1A, 0.0) then Real.posInf
          else
            let
              val invOp = LO.fromFn dt {
                shape = (n, n),
                matvec = fn x => solveVec (fac, x),
                rmatvec = SOME (fn y => solveH (fac, y)),
                matmat = SOME (fn x => solveDense (fac, x)),
                rmatmat = SOME (fn y => solveH (fac, y))
              }
              val invNorm1 = LO.onenormest {t = 2, maxIter = 5, seed = (0wx9E3779B97F4A7C15 : Word64.word)} invOp
            in
              norm1A * invNorm1
            end
        end
    end
end
