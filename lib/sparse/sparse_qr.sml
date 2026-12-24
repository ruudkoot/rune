(* Left-looking sparse Householder QR factorization (A P = Q R) with
   compressed CSC Householder vectors V, CSC upper factor R, rankTol
   detection, least-squares (m >= n), and minimum-norm (m < n) solves.

   Implements: SPARSE_QR *)
structure SparseQr :> SPARSE_QR =
struct
  structure D = TensorDtype
  structure T = Tensor
  structure DT = DynTensor
  structure E = SparseError
  structure M = SparseMat
  structure DS = DynSparse
  structure O = SparseOrder

  type options = {
    ordering : O.ordering,
    rankTol : real option,
    limits : E.limits
  }

  val defaultOptions : options = {
    ordering = O.Colamd,
    rankTol = NONE,
    limits = E.defaultLimits
  }

  datatype num_values =
      RealVals of RealVector.vector
    | CpxVals of RealVector.vector * RealVector.vector

  type 'a symbolic = {
    dtype : 'a D.dtype,
    isComplex : bool,
    isSingle : bool,
    m : int,
    n : int,
    opts : options,
    patRowPtr : int vector,
    patColIdx : int vector,
    colPerm : int vector,
    parent : int vector,
    leftmost : int vector,
    nnzR : int,
    nnzV : int
  }

  type 'a factor = {
    sym : 'a symbolic,
    rColPtr : int vector,
    rRowIdx : int vector,
    rVal : num_values,
    vColPtr : int vector,
    vRowIdx : int vector,
    vVal : num_values,
    vBeta : RealVector.vector,
    rowPerm : int vector,
    pivColOfRow : int vector,
    claimedCount : int,
    rankVal : int,
    nnzV : int,
    nnzR : int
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

  fun classifyDtype (dt : 'a D.dtype) : bool * bool =
    case D.id dt of
      D.F64 => (false, false)
    | D.F32 => (false, true)
    | D.C128 => (true, false)
    | D.C64 => (true, true)
    | _ => E.fail E.InvalidDtype
        ("SparseQr supports F64, F32, C128, C64; got " ^ D.name dt)

  fun checkSameDtype (dt1 : 'a D.dtype, dt2 : 'b D.dtype, who : string) : unit =
    if sameDtypeId (D.id dt1, D.id dt2) then ()
    else E.fail E.InvalidDtype
      (who ^ ": dtype mismatch (" ^ D.name dt1 ^ " vs " ^ D.name dt2 ^ ")")

  fun validateOptions (opts : options) : unit =
    let
      val () =
        case #rankTol opts of
          NONE => ()
        | SOME t =>
            if not (Real.isFinite t) orelse t < 0.0 then
              E.fail E.InvalidOption
                ("SparseQr: rankTol must be finite and >= 0.0, got " ^ Real.toString t)
            else ()
      val lim = #limits opts
    in
      if #maxDim lim < 0 orelse #maxNnz lim < 0 orelse #maxFactorNnz lim < 0 then
        E.fail E.InvalidOption "SparseQr: negative resource limit in options"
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

  fun checkFiniteValues (mat : 'a M.t, who : string) : unit =
    let
      val nnz = M.nnz mat
    in
      case DS.pack mat of
        DS.F64 mf =>
          let
            val rv = M.valuesReal mf
            fun loop i =
              if i >= nnz then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
              else E.fail E.NonFiniteInput (who ^ ": non-finite entry in matrix")
          in
            loop 0
          end
      | DS.F32 _ =>
          let
            val v = M.values mat
            val t = T.fromVector (M.dtype mat) ([nnz], v)
            val tf = DT.unpackExn D.f64 (DT.pack (T.cast D.f64 t))
            val rv = T.toRealVector tf
            fun loop i =
              if i >= nnz then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
              else E.fail E.NonFiniteInput (who ^ ": non-finite entry in matrix")
          in
            loop 0
          end
      | DS.C128 _ =>
          let
            val v = M.values mat
            val t = T.fromVector (M.dtype mat) ([nnz], v)
            val tc = DT.unpackExn D.c128 (DT.pack t)
            val cv = T.toVector tc
            fun loop i =
              if i >= nnz then ()
              else
                let val {re, im} = Vector.sub (cv, i)
                in
                  if Real.isFinite re andalso Real.isFinite im then loop (i + 1)
                  else E.fail E.NonFiniteInput (who ^ ": non-finite entry in matrix")
                end
          in
            loop 0
          end
      | DS.C64 _ =>
          let
            val v = M.values mat
            val t = T.fromVector (M.dtype mat) ([nnz], v)
            val tc = DT.unpackExn D.c128 (DT.pack (T.cast D.c128 t))
            val cv = T.toVector tc
            fun loop i =
              if i >= nnz then ()
              else
                let val {re, im} = Vector.sub (cv, i)
                in
                  if Real.isFinite re andalso Real.isFinite im then loop (i + 1)
                  else E.fail E.NonFiniteInput (who ^ ": non-finite entry in matrix")
                end
          in
            loop 0
          end
      | _ => E.fail E.InvalidDtype (who ^ ": unsupported dtype " ^ D.name (M.dtype mat))
    end

  fun extractCscValues (csc : 'a M.t, who : string) : num_values =
    let
      val nnz = M.nnz csc
    in
      case DS.pack csc of
        DS.F64 mf =>
          let
            val rv = M.valuesReal mf
            fun loop i =
              if i >= nnz then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
              else E.fail E.NonFiniteInput (who ^ ": non-finite entry in matrix")
            val () = loop 0
          in
            RealVals rv
          end
      | DS.F32 _ =>
          let
            val v = M.values csc
            val t = T.fromVector (M.dtype csc) ([nnz], v)
            val tf = DT.unpackExn D.f64 (DT.pack (T.cast D.f64 t))
            val rv = T.toRealVector tf
            fun loop i =
              if i >= nnz then ()
              else if Real.isFinite (RealVector.sub (rv, i)) then loop (i + 1)
              else E.fail E.NonFiniteInput (who ^ ": non-finite entry in matrix")
            val () = loop 0
          in
            RealVals rv
          end
      | DS.C128 _ =>
          let
            val v = M.values csc
            val t = T.fromVector (M.dtype csc) ([nnz], v)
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
                  else E.fail E.NonFiniteInput (who ^ ": non-finite entry in matrix")
                end
            val () = loop 0
          in
            CpxVals (RealArray.vector reArr, RealArray.vector imArr)
          end
      | DS.C64 _ =>
          let
            val v = M.values csc
            val t = T.fromVector (M.dtype csc) ([nnz], v)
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
                  else E.fail E.NonFiniteInput (who ^ ": non-finite entry in matrix")
                end
            val () = loop 0
          in
            CpxVals (RealArray.vector reArr, RealArray.vector imArr)
          end
      | _ => E.fail E.InvalidDtype (who ^ ": unsupported dtype " ^ D.name (M.dtype csc))
    end

  fun checkFiniteTensor (t : 'a T.t, who : string) : unit =
    let
      val fin = T.all {axes = NONE, keepdims = false} (T.isFinite t)
    in
      if T.item fin then ()
      else E.fail E.NonFiniteInput (who ^ ": non-finite value in tensor")
    end

  fun sameIntVec (a : int vector, b : int vector) : bool =
    let
      val n = Vector.length a
    in
      if n <> Vector.length b then false
      else
        let
          fun loop i =
            if i >= n then true
            else Vector.sub (a, i) = Vector.sub (b, i) andalso loop (i + 1)
        in
          loop 0
        end
    end

  fun sortIntsAsc (arr : int array, lo : int, hi : int) : unit =
    let
      val len = hi - lo
    in
      if len <= 1 then ()
      else if len <= 32 then
        let
          fun ins i =
            if i >= hi then ()
            else
              let
                val key = Array.sub (arr, i)
                fun shift j =
                  if j <= lo orelse Array.sub (arr, j - 1) <= key then
                    Array.update (arr, j, key)
                  else
                    (Array.update (arr, j, Array.sub (arr, j - 1));
                     shift (j - 1))
              in
                shift i;
                ins (i + 1)
              end
        in
          ins (lo + 1)
        end
      else
        let
          fun siftDown (root, n) =
            let
              val left = 2 * root + 1
            in
              if left >= n then ()
              else
                let
                  val right = left + 1
                  val best =
                    if right < n andalso Array.sub (arr, lo + right) > Array.sub (arr, lo + left) then
                      right
                    else left
                in
                  if Array.sub (arr, lo + best) > Array.sub (arr, lo + root) then
                    let
                      val tmp = Array.sub (arr, lo + root)
                    in
                      Array.update (arr, lo + root, Array.sub (arr, lo + best));
                      Array.update (arr, lo + best, tmp);
                      siftDown (best, n)
                    end
                  else ()
                end
            end
          fun heapify i =
            if i < 0 then ()
            else (siftDown (i, len); heapify (i - 1))
          fun sortDown endIdx =
            if endIdx <= 1 then ()
            else
              let
                val last = endIdx - 1
                val tmp = Array.sub (arr, lo)
              in
                Array.update (arr, lo, Array.sub (arr, lo + last));
                Array.update (arr, lo + last, tmp);
                siftDown (0, last);
                sortDown last
              end
        in
          heapify (len div 2 - 1);
          sortDown len
        end
    end

  fun sortPairsRealByRow (idxArr : int array, valArr : real array, lo : int, hi : int) : unit =
    let
      val len = hi - lo
    in
      if len <= 1 then ()
      else if len <= 32 then
        let
          fun ins i =
            if i >= hi then ()
            else
              let
                val k = Array.sub (idxArr, i)
                val v = Array.sub (valArr, i)
                fun shift j =
                  if j <= lo orelse Array.sub (idxArr, j - 1) <= k then
                    (Array.update (idxArr, j, k);
                     Array.update (valArr, j, v))
                  else
                    (Array.update (idxArr, j, Array.sub (idxArr, j - 1));
                     Array.update (valArr, j, Array.sub (valArr, j - 1));
                     shift (j - 1))
              in
                shift i;
                ins (i + 1)
              end
        in
          ins (lo + 1)
        end
      else
        let
          fun swap (a, b) =
            let
              val ki = Array.sub (idxArr, a)
              val vi = Array.sub (valArr, a)
            in
              Array.update (idxArr, a, Array.sub (idxArr, b));
              Array.update (valArr, a, Array.sub (valArr, b));
              Array.update (idxArr, b, ki);
              Array.update (valArr, b, vi)
            end
          fun siftDown (root, n) =
            let val left = 2 * root + 1
            in
              if left >= n then ()
              else
                let
                  val right = left + 1
                  val best =
                    if right < n andalso Array.sub (idxArr, lo + right) > Array.sub (idxArr, lo + left) then
                      right
                    else left
                in
                  if Array.sub (idxArr, lo + best) > Array.sub (idxArr, lo + root) then
                    (swap (lo + root, lo + best); siftDown (best, n))
                  else ()
                end
            end
          fun heapify i = if i < 0 then () else (siftDown (i, len); heapify (i - 1))
          fun sortDown endIdx =
            if endIdx <= 1 then ()
            else
              let val last = endIdx - 1
              in
                swap (lo, lo + last);
                siftDown (0, last);
                sortDown last
              end
        in
          heapify (len div 2 - 1);
          sortDown len
        end
    end

  fun sortPairsCpxByRow (idxArr : int array, reArr : real array, imArr : real array, lo : int, hi : int) : unit =
    let
      val len = hi - lo
    in
      if len <= 1 then ()
      else if len <= 32 then
        let
          fun ins i =
            if i >= hi then ()
            else
              let
                val k = Array.sub (idxArr, i)
                val vr = Array.sub (reArr, i)
                val vi = Array.sub (imArr, i)
                fun shift j =
                  if j <= lo orelse Array.sub (idxArr, j - 1) <= k then
                    (Array.update (idxArr, j, k);
                     Array.update (reArr, j, vr);
                     Array.update (imArr, j, vi))
                  else
                    (Array.update (idxArr, j, Array.sub (idxArr, j - 1));
                     Array.update (reArr, j, Array.sub (reArr, j - 1));
                     Array.update (imArr, j, Array.sub (imArr, j - 1));
                     shift (j - 1))
              in
                shift i;
                ins (i + 1)
              end
        in
          ins (lo + 1)
        end
      else
        let
          fun swap (a, b) =
            let
              val ki = Array.sub (idxArr, a)
              val vr = Array.sub (reArr, a)
              val vi = Array.sub (imArr, a)
            in
              Array.update (idxArr, a, Array.sub (idxArr, b));
              Array.update (reArr, a, Array.sub (reArr, b));
              Array.update (imArr, a, Array.sub (imArr, b));
              Array.update (idxArr, b, ki);
              Array.update (reArr, b, vr);
              Array.update (imArr, b, vi)
            end
          fun siftDown (root, n) =
            let val left = 2 * root + 1
            in
              if left >= n then ()
              else
                let
                  val right = left + 1
                  val best =
                    if right < n andalso Array.sub (idxArr, lo + right) > Array.sub (idxArr, lo + left) then
                      right
                    else left
                in
                  if Array.sub (idxArr, lo + best) > Array.sub (idxArr, lo + root) then
                    (swap (lo + root, lo + best); siftDown (best, n))
                  else ()
                end
            end
          fun heapify i = if i < 0 then () else (siftDown (i, len); heapify (i - 1))
          fun sortDown endIdx =
            if endIdx <= 1 then ()
            else
              let val last = endIdx - 1
              in
                swap (lo, lo + last);
                siftDown (0, last);
                sortDown last
              end
        in
          heapify (len div 2 - 1);
          sortDown len
        end
    end

  (* ---- Expandable Buffers for Compressed CSC Factor Storage ---- *)

  type real_csc_buf = {
    idx : int array ref,
    va : real array ref,
    len : int ref
  }

  type cpx_csc_buf = {
    idx : int array ref,
    re : real array ref,
    im : real array ref,
    len : int ref
  }

  fun mkRealBuf (initCap : int) : real_csc_buf =
    let val c = Int.max (16, initCap)
    in
      {idx = ref (Array.array (c, 0)),
       va = ref (Array.array (c, 0.0)),
       len = ref 0}
    end

  fun mkCpxBuf (initCap : int) : cpx_csc_buf =
    let val c = Int.max (16, initCap)
    in
      {idx = ref (Array.array (c, 0)),
       re = ref (Array.array (c, 0.0)),
       im = ref (Array.array (c, 0.0)),
       len = ref 0}
    end

  fun ensureRealBuf (buf : real_csc_buf, need : int) : unit =
    let
      val cur = Array.length (! (#idx buf))
    in
      if need <= cur then ()
      else
        let
          fun grow c = if c >= need then c else grow (Int.min (2 * c, need + c))
          val newCap = grow cur
          val oldLen = ! (#len buf)
          val nIdx = Array.array (newCap, 0)
          val nVa = Array.array (newCap, 0.0)
          val oIdx = ! (#idx buf)
          val oVa = ! (#va buf)
          fun cp i =
            if i >= oldLen then ()
            else (Array.update (nIdx, i, Array.sub (oIdx, i));
                  Array.update (nVa, i, Array.sub (oVa, i));
                  cp (i + 1))
        in
          cp 0;
          #idx buf := nIdx;
          #va buf := nVa
        end
    end

  fun ensureCpxBuf (buf : cpx_csc_buf, need : int) : unit =
    let
      val cur = Array.length (! (#idx buf))
    in
      if need <= cur then ()
      else
        let
          fun grow c = if c >= need then c else grow (Int.min (2 * c, need + c))
          val newCap = grow cur
          val oldLen = ! (#len buf)
          val nIdx = Array.array (newCap, 0)
          val nRe = Array.array (newCap, 0.0)
          val nIm = Array.array (newCap, 0.0)
          val oIdx = ! (#idx buf)
          val oRe = ! (#re buf)
          val oIm = ! (#im buf)
          fun cp i =
            if i >= oldLen then ()
            else (Array.update (nIdx, i, Array.sub (oIdx, i));
                  Array.update (nRe, i, Array.sub (oRe, i));
                  Array.update (nIm, i, Array.sub (oIm, i));
                  cp (i + 1))
        in
          cp 0;
          #idx buf := nIdx;
          #re buf := nRe;
          #im buf := nIm
        end
    end

  (* ---- Symbolic Analysis ---- *)

  fun analyze (opts : options) (a : 'a M.t) : 'a symbolic =
    let
      val () = validateOptions opts
      val dt = M.dtype a
      val (isComplex, isSingle) = classifyDtype dt
      val lim = #limits opts
      val m = M.rows a
      val n = M.cols a
      val nnz = M.nnz a
      val () =
        if m > #maxDim lim orelse n > #maxDim lim then
          E.fail E.LimitExceeded
            ("SparseQr.analyze: matrix dimension (" ^ Int.toString m ^ " x "
             ^ Int.toString n ^ ") exceeds maxDim " ^ Int.toString (#maxDim lim))
        else if nnz > #maxNnz lim then
          E.fail E.LimitExceeded
            ("SparseQr.analyze: nnz " ^ Int.toString nnz ^ " exceeds maxNnz "
             ^ Int.toString (#maxNnz lim))
        else ()
      val csr = M.toCsr a
      val () = checkFiniteValues (csr, "SparseQr.analyze")
      val symQr = O.symbolicQr (#ordering opts) csr
      val estTotal = IntInf.+ (IntInf.fromInt (#nnzR symQr), IntInf.fromInt (#nnzV symQr))
      val maxF = IntInf.fromInt (#maxFactorNnz lim)
      val () =
        if IntInf.> (estTotal, maxF) then
          E.fail E.FillLimitExceeded
            ("SparseQr.analyze: estimated factor nnz " ^ IntInf.toString estTotal
             ^ " exceeds maxFactorNnz " ^ IntInf.toString maxF)
        else ()
    in
      {
        dtype = dt,
        isComplex = isComplex,
        isSingle = isSingle,
        m = m,
        n = n,
        opts = opts,
        patRowPtr = M.rowPtr csr,
        patColIdx = M.colIdx csr,
        colPerm = #colPerm symQr,
        parent = #parent symQr,
        leftmost = #leftmost symQr,
        nnzR = #nnzR symQr,
        nnzV = #nnzV symQr
      }
    end

  (* ---- Numeric Factorization (Real & Complex) ---- *)

  fun checkPatternAndExtract (sym : 'a symbolic, a : 'a M.t, who : string) : 'a M.t * num_values =
    let
      val () = checkSameDtype (#dtype sym, M.dtype a, who)
      val m = #m sym
      val n = #n sym
      val () =
        if M.rows a <> m orelse M.cols a <> n then
          E.fail E.DimensionMismatch
            (who ^ ": expected " ^ Int.toString m ^ " x " ^ Int.toString n
             ^ ", got " ^ Int.toString (M.rows a) ^ " x " ^ Int.toString (M.cols a))
        else ()
      val csr = M.toCsr a
      val () =
        if not (sameIntVec (#patRowPtr sym, M.rowPtr csr))
           orelse not (sameIntVec (#patColIdx sym, M.colIdx csr)) then
          E.fail E.PatternMismatch (who ^ ": matrix sparsity pattern differs from symbolic analysis")
        else ()
      val csc = M.toCsc csr
      val vals = extractCscValues (csc, who)
    in
      (csc, vals)
    end

  fun factorizeReal (sym : 'a symbolic, csc : 'a M.t, rv : RealVector.vector) : 'a factor =
    let
      val m = #m sym
      val n = #n sym
      val opts = #opts sym
      val maxF = IntInf.fromInt (#maxFactorNnz (#limits opts))
      val colPerm = #colPerm sym
      val parent = #parent sym
      val leftmost = #leftmost sym
      val cp = M.colPtr csc
      val ri = M.rowIdx csc

      val rColPtr = Array.array (n + 1, 0)
      val vColPtr = Array.array (n + 1, 0)
      val vBetaArr = RealArray.array (n, 0.0)
      val rBuf = mkRealBuf (Int.max (16, #nnzR sym))
      val vBuf = mkRealBuf (Int.max (16, #nnzV sym))

      val xArr = Array.array (m, 0.0)
      val xMark = Array.array (m, 0)
      val xSupp = Array.array (m, 0)
      val xSuppLen = ref 0

      val rMark = Array.array (n, 0)
      val reachBuf = Array.array (n, 0)

      val rowPerm = Array.array (m, ~1)
      val invRowPerm = Array.array (m, ~1)
      val pivColOfRow = Array.array (m, ~1)
      val diagMagOfRow = Array.array (m, 0.0)
      val claimedCount = ref 0

      val uIdxArr = Array.array (m, 0)
      val uValArr = Array.array (m, 0.0)
      val cIdxArr = Array.array (m, 0)
      val cValArr = Array.array (m, 0.0)

      val totalFactorNnz = ref (IntInf.fromInt 0)
      val maxColNorm = ref 0.0

      fun checkAddFill count =
        let val next = IntInf.+ (!totalFactorNnz, IntInf.fromInt count)
        in
          if IntInf.> (next, maxF) orelse IntInf.> (next, maxIntInf) then
            E.fail E.FillLimitExceeded
              ("SparseQr.factorize: factor nnz " ^ IntInf.toString next
               ^ " exceeds maxFactorNnz " ^ IntInf.toString maxF)
          else totalFactorNnz := next
        end

      fun stepCol k =
        if k >= n then ()
        else
          let
            val tag = k + 1
            val () = xSuppLen := 0
            val origCol = Vector.sub (colPerm, k)
            val cs = Vector.sub (cp, origCol)
            val ce = Vector.sub (cp, origCol + 1)

            (* 1. Load C[:, k] into sparse workspace x and find column norm & tree reach *)
            val reachLen = ref 0
            fun markAncestor u =
              if u = ~1 orelse u >= k orelse Array.sub (rMark, u) = tag then ()
              else
                (Array.update (rMark, u, tag);
                 Array.update (reachBuf, !reachLen, u);
                 reachLen := !reachLen + 1;
                 markAncestor (Vector.sub (parent, u)))

            fun loadLoop (p, maxE, sumSqScaled) =
              if p >= ce then (maxE, sumSqScaled)
              else
                let
                  val r = Vector.sub (ri, p)
                  val v = RealVector.sub (rv, p)
                  val av = Real.abs v
                in
                  Array.update (xArr, r, v);
                  Array.update (xMark, r, tag);
                  Array.update (xSupp, !xSuppLen, r);
                  xSuppLen := !xSuppLen + 1;
                  markAncestor (Vector.sub (leftmost, r));
                  if Real.== (av, 0.0) then loadLoop (p + 1, maxE, sumSqScaled)
                  else if av > maxE then
                    let val ratio = if Real.== (maxE, 0.0) then 0.0 else maxE / av
                    in loadLoop (p + 1, av, 1.0 + sumSqScaled * ratio * ratio) end
                  else
                    let val ratio = av / maxE
                    in loadLoop (p + 1, maxE, sumSqScaled + ratio * ratio) end
                end
            val (cMax, cSumSq) = loadLoop (cs, 0.0, 0.0)
            val colNorm = if Real.== (cMax, 0.0) then 0.0 else cMax * Math.sqrt cSumSq
            val () = if colNorm > !maxColNorm then maxColNorm := colNorm else ()

            (* 2. Apply reachable previous Householder reflections H_j in ascending order *)
            val rLen = !reachLen
            val () = sortIntsAsc (reachBuf, 0, rLen)
            val vIdxRead = ! (#idx vBuf)
            val vValRead = ! (#va vBuf)

            fun applyReach idx =
              if idx >= rLen then ()
              else
                let
                  val j = Array.sub (reachBuf, idx)
                  val vs = Array.sub (vColPtr, j)
                  val ve = Array.sub (vColPtr, j + 1)
                  val beta = RealArray.sub (vBetaArr, j)
                in
                  if vs < ve andalso not (Real.== (beta, 0.0)) then
                    let
                      fun dotLoop (p, acc) =
                        if p >= ve then acc
                        else
                          let val r = Array.sub (vIdxRead, p)
                          in
                            if Array.sub (xMark, r) = tag then
                              dotLoop (p + 1, acc + Array.sub (vValRead, p) * Array.sub (xArr, r))
                            else dotLoop (p + 1, acc)
                          end
                      val dot = dotLoop (vs, 0.0)
                    in
                      if not (Real.== (dot, 0.0)) then
                        let
                          val sc = beta * dot
                          fun updLoop p =
                            if p >= ve then ()
                            else
                              let
                                val r = Array.sub (vIdxRead, p)
                                val vv = Array.sub (vValRead, p)
                              in
                                if Array.sub (xMark, r) <> tag then
                                  (Array.update (xMark, r, tag);
                                   Array.update (xArr, r, ~ (sc * vv));
                                   Array.update (xSupp, !xSuppLen, r);
                                   xSuppLen := !xSuppLen + 1)
                                else
                                  Array.update (xArr, r, Array.sub (xArr, r) - sc * vv);
                                updLoop (p + 1)
                              end
                        in
                          updLoop vs
                        end
                      else ()
                    end
                  else ();
                  applyReach (idx + 1)
                end
            val () = applyReach 0

            (* 3. Partition xSupp into claimed rows (R entries) and unclaimed rows (U_k) *)
            val suppN = !xSuppLen
            fun partLoop (i, cCnt, uCnt, bestIdx, bestMag) =
              if i >= suppN then (cCnt, uCnt, bestIdx, bestMag)
              else
                let
                  val r = Array.sub (xSupp, i)
                  val v = Array.sub (xArr, r)
                  val ir = Array.sub (invRowPerm, r)
                in
                  if ir <> ~1 then
                    if Real.== (v, 0.0) then
                      partLoop (i + 1, cCnt, uCnt, bestIdx, bestMag)
                    else
                      (Array.update (cIdxArr, cCnt, ir);
                       Array.update (cValArr, cCnt, v);
                       partLoop (i + 1, cCnt + 1, uCnt, bestIdx, bestMag))
                  else
                    let val av = Real.abs v
                    in
                      if Real.== (av, 0.0) then
                        partLoop (i + 1, cCnt, uCnt, bestIdx, bestMag)
                      else
                        (Array.update (uIdxArr, uCnt, r);
                         Array.update (uValArr, uCnt, v);
                         if av > bestMag then
                           partLoop (i + 1, cCnt, uCnt + 1, uCnt, av)
                         else
                           partLoop (i + 1, cCnt, uCnt + 1, bestIdx, bestMag))
                    end
                end
            val (cCnt, uCnt, bestIdx, bestMag) = partLoop (0, 0, 0, ~1, 0.0)
            val () = sortPairsRealByRow (cIdxArr, cValArr, 0, cCnt)

            (* 4. Emit Householder reflection on U_k if non-zero, and emit column k of R *)
            val vStart = ! (#len vBuf)
            val () = Array.update (vColPtr, k, vStart)
            val rStart = ! (#len rBuf)
            val () = Array.update (rColPtr, k, rStart)

            val hasDiag =
              if uCnt = 0 orelse Real.== (bestMag, 0.0) then
                (Array.update (vColPtr, k + 1, vStart);
                 RealArray.update (vBetaArr, k, 0.0);
                 false)
              else
                let
                  val pivRow = Array.sub (uIdxArr, bestIdx)
                  val u0 = Array.sub (uValArr, bestIdx)
                  val rIdx = !claimedCount
                  val () = claimedCount := rIdx + 1
                  val () = Array.update (rowPerm, rIdx, pivRow)
                  val () = Array.update (invRowPerm, pivRow, rIdx)
                  val () = Array.update (pivColOfRow, rIdx, k)

                  (* Scaled Euclidean norm over uValArr[0 .. uCnt - 1] *)
                  fun normLoop (i, ssq) =
                    if i >= uCnt then bestMag * Math.sqrt ssq
                    else
                      let val ratio = Array.sub (uValArr, i) / bestMag
                      in normLoop (i + 1, ssq + ratio * ratio) end
                  val sigma = normLoop (0, 0.0)
                  val () = Array.update (diagMagOfRow, rIdx, sigma)

                  val gamma =
                    if uCnt = 1 then
                      (Array.update (vColPtr, k + 1, vStart);
                       RealArray.update (vBetaArr, k, 0.0);
                       u0)
                    else
                      let
                        val g = if u0 >= 0.0 then ~sigma else sigma
                        val w0 = u0 - g
                        (* Move pivRow to slot 0 of uIdxArr/uValArr and sort tail [1 .. uCnt - 1] *)
                        val tmpI = Array.sub (uIdxArr, 0)
                        val tmpV = Array.sub (uValArr, 0)
                        val () = Array.update (uIdxArr, 0, pivRow)
                        val () = Array.update (uValArr, 0, 1.0)
                        val () =
                          if bestIdx <> 0 then
                            (Array.update (uIdxArr, bestIdx, tmpI);
                             Array.update (uValArr, bestIdx, tmpV))
                          else ()
                        val () = sortPairsRealByRow (uIdxArr, uValArr, 1, uCnt)
                        val () = checkAddFill uCnt
                        val () = ensureRealBuf (vBuf, vStart + uCnt)
                        val vIdxDst = ! (#idx vBuf)
                        val vValDst = ! (#va vBuf)
                        val () = Array.update (vIdxDst, vStart, pivRow)
                        val () = Array.update (vValDst, vStart, 1.0)
                        fun fillV (i, sumSqTail) =
                          if i >= uCnt then sumSqTail
                          else
                            let
                              val vi = Array.sub (uValArr, i) / w0
                            in
                              Array.update (vIdxDst, vStart + i, Array.sub (uIdxArr, i));
                              Array.update (vValDst, vStart + i, vi);
                              fillV (i + 1, sumSqTail + vi * vi)
                            end
                        val sumSqTail = fillV (1, 0.0)
                        val beta = 2.0 / (1.0 + sumSqTail)
                      in
                        #len vBuf := vStart + uCnt;
                        Array.update (vColPtr, k + 1, vStart + uCnt);
                        RealArray.update (vBetaArr, k, beta);
                        g
                      end
                in
                  Array.update (cIdxArr, cCnt, rIdx);
                  Array.update (cValArr, cCnt, gamma);
                  true
                end

            val rColLen = if hasDiag then cCnt + 1 else cCnt
            val () = checkAddFill rColLen
            val () = ensureRealBuf (rBuf, rStart + rColLen)
            val rIdxDst = ! (#idx rBuf)
            val rValDst = ! (#va rBuf)
            fun writeR i =
              if i >= rColLen then ()
              else
                (Array.update (rIdxDst, rStart + i, Array.sub (cIdxArr, i));
                 Array.update (rValDst, rStart + i, Array.sub (cValArr, i));
                 writeR (i + 1))
            val () = writeR 0
            val () = #len rBuf := rStart + rColLen
            val () = Array.update (rColPtr, k + 1, rStart + rColLen)
          in
            stepCol (k + 1)
          end

      val () = stepCol 0

      (* Append any unclaimed rows to rowPerm so rowPerm is a full permutation of 0 .. m - 1 *)
      val finalClaimed = !claimedCount
      fun fillRestRows (r, dst) =
        if r >= m then ()
        else if Array.sub (invRowPerm, r) = ~1 then
          (Array.update (rowPerm, dst, r);
           fillRestRows (r + 1, dst + 1))
        else fillRestRows (r + 1, dst)
      val () = fillRestRows (0, finalClaimed)

      val eps = if #isSingle sym then 1.1920928955078125e~7 else 2.220446049250313e~16
      val effTol =
        case #rankTol opts of
          SOME t => t
        | NONE => 16.0 * Real.fromInt (Int.max (1, Int.max (m, n))) * eps * (!maxColNorm)
      fun countRank (i, acc) =
        if i >= finalClaimed then acc
        else if Array.sub (diagMagOfRow, i) > effTol then countRank (i + 1, acc + 1)
        else countRank (i + 1, acc)
      val rankVal = countRank (0, 0)

      val nnzR = ! (#len rBuf)
      val nnzV = ! (#len vBuf)
      val rIdxVec = Vector.tabulate (nnzR, fn i => Array.sub (! (#idx rBuf), i))
      val rValVec = RealVector.tabulate (nnzR, fn i => Array.sub (! (#va rBuf), i))
      val vIdxVec = Vector.tabulate (nnzV, fn i => Array.sub (! (#idx vBuf), i))
      val vValVec = RealVector.tabulate (nnzV, fn i => Array.sub (! (#va vBuf), i))
    in
      {
        sym = sym,
        rColPtr = Array.vector rColPtr,
        rRowIdx = rIdxVec,
        rVal = RealVals rValVec,
        vColPtr = Array.vector vColPtr,
        vRowIdx = vIdxVec,
        vVal = RealVals vValVec,
        vBeta = RealArray.vector vBetaArr,
        rowPerm = Array.vector rowPerm,
        pivColOfRow = Array.vector pivColOfRow,
        claimedCount = finalClaimed,
        rankVal = rankVal,
        nnzV = nnzV,
        nnzR = nnzR
      }
    end

  fun factorizeCpx (sym : 'a symbolic, csc : 'a M.t,
                    inRe : RealVector.vector, inIm : RealVector.vector) : 'a factor =
    let
      val m = #m sym
      val n = #n sym
      val opts = #opts sym
      val maxF = IntInf.fromInt (#maxFactorNnz (#limits opts))
      val colPerm = #colPerm sym
      val parent = #parent sym
      val leftmost = #leftmost sym
      val cp = M.colPtr csc
      val ri = M.rowIdx csc

      val rColPtr = Array.array (n + 1, 0)
      val vColPtr = Array.array (n + 1, 0)
      val vBetaArr = RealArray.array (n, 0.0)
      val rBuf = mkCpxBuf (Int.max (16, #nnzR sym))
      val vBuf = mkCpxBuf (Int.max (16, #nnzV sym))

      val xRe = Array.array (m, 0.0)
      val xIm = Array.array (m, 0.0)
      val xMark = Array.array (m, 0)
      val xSupp = Array.array (m, 0)
      val xSuppLen = ref 0

      val rMark = Array.array (n, 0)
      val reachBuf = Array.array (n, 0)

      val rowPerm = Array.array (m, ~1)
      val invRowPerm = Array.array (m, ~1)
      val pivColOfRow = Array.array (m, ~1)
      val diagMagOfRow = Array.array (m, 0.0)
      val claimedCount = ref 0

      val uIdxArr = Array.array (m, 0)
      val uReArr = Array.array (m, 0.0)
      val uImArr = Array.array (m, 0.0)
      val cIdxArr = Array.array (m, 0)
      val cReArr = Array.array (m, 0.0)
      val cImArr = Array.array (m, 0.0)

      val totalFactorNnz = ref (IntInf.fromInt 0)
      val maxColNorm = ref 0.0

      fun checkAddFill count =
        let val next = IntInf.+ (!totalFactorNnz, IntInf.fromInt count)
        in
          if IntInf.> (next, maxF) orelse IntInf.> (next, maxIntInf) then
            E.fail E.FillLimitExceeded
              ("SparseQr.factorize: factor nnz " ^ IntInf.toString next
               ^ " exceeds maxFactorNnz " ^ IntInf.toString maxF)
          else totalFactorNnz := next
        end

      fun stepCol k =
        if k >= n then ()
        else
          let
            val tag = k + 1
            val () = xSuppLen := 0
            val origCol = Vector.sub (colPerm, k)
            val cs = Vector.sub (cp, origCol)
            val ce = Vector.sub (cp, origCol + 1)

            val reachLen = ref 0
            fun markAncestor u =
              if u = ~1 orelse u >= k orelse Array.sub (rMark, u) = tag then ()
              else
                (Array.update (rMark, u, tag);
                 Array.update (reachBuf, !reachLen, u);
                 reachLen := !reachLen + 1;
                 markAncestor (Vector.sub (parent, u)))

            fun loadLoop (p, maxE, sumSqScaled) =
              if p >= ce then (maxE, sumSqScaled)
              else
                let
                  val r = Vector.sub (ri, p)
                  val vr = RealVector.sub (inRe, p)
                  val vi = RealVector.sub (inIm, p)
                  val av = hypot (vr, vi)
                in
                  Array.update (xRe, r, vr);
                  Array.update (xIm, r, vi);
                  Array.update (xMark, r, tag);
                  Array.update (xSupp, !xSuppLen, r);
                  xSuppLen := !xSuppLen + 1;
                  markAncestor (Vector.sub (leftmost, r));
                  if Real.== (av, 0.0) then loadLoop (p + 1, maxE, sumSqScaled)
                  else if av > maxE then
                    let val ratio = if Real.== (maxE, 0.0) then 0.0 else maxE / av
                    in loadLoop (p + 1, av, 1.0 + sumSqScaled * ratio * ratio) end
                  else
                    let val ratio = av / maxE
                    in loadLoop (p + 1, maxE, sumSqScaled + ratio * ratio) end
                end
            val (cMax, cSumSq) = loadLoop (cs, 0.0, 0.0)
            val colNorm = if Real.== (cMax, 0.0) then 0.0 else cMax * Math.sqrt cSumSq
            val () = if colNorm > !maxColNorm then maxColNorm := colNorm else ()

            val rLen = !reachLen
            val () = sortIntsAsc (reachBuf, 0, rLen)
            val vIdxRead = ! (#idx vBuf)
            val vReRead = ! (#re vBuf)
            val vImRead = ! (#im vBuf)

            fun applyReach idx =
              if idx >= rLen then ()
              else
                let
                  val j = Array.sub (reachBuf, idx)
                  val vs = Array.sub (vColPtr, j)
                  val ve = Array.sub (vColPtr, j + 1)
                  val beta = RealArray.sub (vBetaArr, j)
                in
                  if vs < ve andalso not (Real.== (beta, 0.0)) then
                    let
                      (* dot = sum conj(v) * x *)
                      fun dotLoop (p, accR, accI) =
                        if p >= ve then (accR, accI)
                        else
                          let val r = Array.sub (vIdxRead, p)
                          in
                            if Array.sub (xMark, r) = tag then
                              let
                                val vr = Array.sub (vReRead, p)
                                val vi = Array.sub (vImRead, p)
                                val xr = Array.sub (xRe, r)
                                val xi = Array.sub (xIm, r)
                              in
                                dotLoop (p + 1, accR + vr * xr + vi * xi, accI + vr * xi - vi * xr)
                              end
                            else dotLoop (p + 1, accR, accI)
                          end
                      val (dr, di) = dotLoop (vs, 0.0, 0.0)
                    in
                      if not (Real.== (dr, 0.0)) orelse not (Real.== (di, 0.0)) then
                        let
                          val sr = beta * dr
                          val si = beta * di
                          fun updLoop p =
                            if p >= ve then ()
                            else
                              let
                                val r = Array.sub (vIdxRead, p)
                                val vr = Array.sub (vReRead, p)
                                val vi = Array.sub (vImRead, p)
                                val pr = sr * vr - si * vi
                                val pi = sr * vi + si * vr
                              in
                                if Array.sub (xMark, r) <> tag then
                                  (Array.update (xMark, r, tag);
                                   Array.update (xRe, r, ~pr);
                                   Array.update (xIm, r, ~pi);
                                   Array.update (xSupp, !xSuppLen, r);
                                   xSuppLen := !xSuppLen + 1)
                                else
                                  (Array.update (xRe, r, Array.sub (xRe, r) - pr);
                                   Array.update (xIm, r, Array.sub (xIm, r) - pi));
                                updLoop (p + 1)
                              end
                        in
                          updLoop vs
                        end
                      else ()
                    end
                  else ();
                  applyReach (idx + 1)
                end
            val () = applyReach 0

            val suppN = !xSuppLen
            fun partLoop (i, cCnt, uCnt, bestIdx, bestMag) =
              if i >= suppN then (cCnt, uCnt, bestIdx, bestMag)
              else
                let
                  val r = Array.sub (xSupp, i)
                  val vr = Array.sub (xRe, r)
                  val vi = Array.sub (xIm, r)
                  val ir = Array.sub (invRowPerm, r)
                in
                  if ir <> ~1 then
                    if Real.== (vr, 0.0) andalso Real.== (vi, 0.0) then
                      partLoop (i + 1, cCnt, uCnt, bestIdx, bestMag)
                    else
                      (Array.update (cIdxArr, cCnt, ir);
                       Array.update (cReArr, cCnt, vr);
                       Array.update (cImArr, cCnt, vi);
                       partLoop (i + 1, cCnt + 1, uCnt, bestIdx, bestMag))
                  else
                    let val av = hypot (vr, vi)
                    in
                      if Real.== (av, 0.0) then
                        partLoop (i + 1, cCnt, uCnt, bestIdx, bestMag)
                      else
                        (Array.update (uIdxArr, uCnt, r);
                         Array.update (uReArr, uCnt, vr);
                         Array.update (uImArr, uCnt, vi);
                         if av > bestMag then
                           partLoop (i + 1, cCnt, uCnt + 1, uCnt, av)
                         else
                           partLoop (i + 1, cCnt, uCnt + 1, bestIdx, bestMag))
                    end
                end
            val (cCnt, uCnt, bestIdx, bestMag) = partLoop (0, 0, 0, ~1, 0.0)
            val () = sortPairsCpxByRow (cIdxArr, cReArr, cImArr, 0, cCnt)

            val vStart = ! (#len vBuf)
            val () = Array.update (vColPtr, k, vStart)
            val rStart = ! (#len rBuf)
            val () = Array.update (rColPtr, k, rStart)

            val hasDiag =
              if uCnt = 0 orelse Real.== (bestMag, 0.0) then
                (Array.update (vColPtr, k + 1, vStart);
                 RealArray.update (vBetaArr, k, 0.0);
                 false)
              else
                let
                  val pivRow = Array.sub (uIdxArr, bestIdx)
                  val u0r = Array.sub (uReArr, bestIdx)
                  val u0i = Array.sub (uImArr, bestIdx)
                  val rIdx = !claimedCount
                  val () = claimedCount := rIdx + 1
                  val () = Array.update (rowPerm, rIdx, pivRow)
                  val () = Array.update (invRowPerm, pivRow, rIdx)
                  val () = Array.update (pivColOfRow, rIdx, k)

                  fun normLoop (i, ssq) =
                    if i >= uCnt then bestMag * Math.sqrt ssq
                    else
                      let
                        val rr = Array.sub (uReArr, i) / bestMag
                        val ri = Array.sub (uImArr, i) / bestMag
                      in
                        normLoop (i + 1, ssq + rr * rr + ri * ri)
                      end
                  val sigma = normLoop (0, 0.0)
                  val () = Array.update (diagMagOfRow, rIdx, sigma)

                  val (gamR, gamI) =
                    if uCnt = 1 then
                      (Array.update (vColPtr, k + 1, vStart);
                       RealArray.update (vBetaArr, k, 0.0);
                       (u0r, u0i))
                    else
                      let
                        val absU0 = bestMag
                        val (sr, si) =
                          if absU0 > 0.0 then (u0r / absU0, u0i / absU0) else (1.0, 0.0)
                        val gr = ~ (sr * sigma)
                        val gi = ~ (si * sigma)
                        val w0r = u0r - gr
                        val w0i = u0i - gi
                        val tmpI = Array.sub (uIdxArr, 0)
                        val tmpR = Array.sub (uReArr, 0)
                        val tmpM = Array.sub (uImArr, 0)
                        val () = Array.update (uIdxArr, 0, pivRow)
                        val () = Array.update (uReArr, 0, 1.0)
                        val () = Array.update (uImArr, 0, 0.0)
                        val () =
                          if bestIdx <> 0 then
                            (Array.update (uIdxArr, bestIdx, tmpI);
                             Array.update (uReArr, bestIdx, tmpR);
                             Array.update (uImArr, bestIdx, tmpM))
                          else ()
                        val () = sortPairsCpxByRow (uIdxArr, uReArr, uImArr, 1, uCnt)
                        val () = checkAddFill uCnt
                        val () = ensureCpxBuf (vBuf, vStart + uCnt)
                        val vIdxDst = ! (#idx vBuf)
                        val vReDst = ! (#re vBuf)
                        val vImDst = ! (#im vBuf)
                        val () = Array.update (vIdxDst, vStart, pivRow)
                        val () = Array.update (vReDst, vStart, 1.0)
                        val () = Array.update (vImDst, vStart, 0.0)
                        fun fillV (i, sumSqTail) =
                          if i >= uCnt then sumSqTail
                          else
                            let
                              val (vr, vi) =
                                cDiv (Array.sub (uReArr, i), Array.sub (uImArr, i), w0r, w0i)
                            in
                              Array.update (vIdxDst, vStart + i, Array.sub (uIdxArr, i));
                              Array.update (vReDst, vStart + i, vr);
                              Array.update (vImDst, vStart + i, vi);
                              fillV (i + 1, sumSqTail + vr * vr + vi * vi)
                            end
                        val sumSqTail = fillV (1, 0.0)
                        val beta = 2.0 / (1.0 + sumSqTail)
                      in
                        #len vBuf := vStart + uCnt;
                        Array.update (vColPtr, k + 1, vStart + uCnt);
                        RealArray.update (vBetaArr, k, beta);
                        (gr, gi)
                      end
                in
                  Array.update (cIdxArr, cCnt, rIdx);
                  Array.update (cReArr, cCnt, gamR);
                  Array.update (cImArr, cCnt, gamI);
                  true
                end

            val rColLen = if hasDiag then cCnt + 1 else cCnt
            val () = checkAddFill rColLen
            val () = ensureCpxBuf (rBuf, rStart + rColLen)
            val rIdxDst = ! (#idx rBuf)
            val rReDst = ! (#re rBuf)
            val rImDst = ! (#im rBuf)
            fun writeR i =
              if i >= rColLen then ()
              else
                (Array.update (rIdxDst, rStart + i, Array.sub (cIdxArr, i));
                 Array.update (rReDst, rStart + i, Array.sub (cReArr, i));
                 Array.update (rImDst, rStart + i, Array.sub (cImArr, i));
                 writeR (i + 1))
            val () = writeR 0
            val () = #len rBuf := rStart + rColLen
            val () = Array.update (rColPtr, k + 1, rStart + rColLen)
          in
            stepCol (k + 1)
          end

      val () = stepCol 0

      val finalClaimed = !claimedCount
      fun fillRestRows (r, dst) =
        if r >= m then ()
        else if Array.sub (invRowPerm, r) = ~1 then
          (Array.update (rowPerm, dst, r);
           fillRestRows (r + 1, dst + 1))
        else fillRestRows (r + 1, dst)
      val () = fillRestRows (0, finalClaimed)

      val eps = if #isSingle sym then 1.1920928955078125e~7 else 2.220446049250313e~16
      val effTol =
        case #rankTol opts of
          SOME t => t
        | NONE => 16.0 * Real.fromInt (Int.max (1, Int.max (m, n))) * eps * (!maxColNorm)
      fun countRank (i, acc) =
        if i >= finalClaimed then acc
        else if Array.sub (diagMagOfRow, i) > effTol then countRank (i + 1, acc + 1)
        else countRank (i + 1, acc)
      val rankVal = countRank (0, 0)

      val nnzR = ! (#len rBuf)
      val nnzV = ! (#len vBuf)
      val rIdxVec = Vector.tabulate (nnzR, fn i => Array.sub (! (#idx rBuf), i))
      val rReVec = RealVector.tabulate (nnzR, fn i => Array.sub (! (#re rBuf), i))
      val rImVec = RealVector.tabulate (nnzR, fn i => Array.sub (! (#im rBuf), i))
      val vIdxVec = Vector.tabulate (nnzV, fn i => Array.sub (! (#idx vBuf), i))
      val vReVec = RealVector.tabulate (nnzV, fn i => Array.sub (! (#re vBuf), i))
      val vImVec = RealVector.tabulate (nnzV, fn i => Array.sub (! (#im vBuf), i))
    in
      {
        sym = sym,
        rColPtr = Array.vector rColPtr,
        rRowIdx = rIdxVec,
        rVal = CpxVals (rReVec, rImVec),
        vColPtr = Array.vector vColPtr,
        vRowIdx = vIdxVec,
        vVal = CpxVals (vReVec, vImVec),
        vBeta = RealArray.vector vBetaArr,
        rowPerm = Array.vector rowPerm,
        pivColOfRow = Array.vector pivColOfRow,
        claimedCount = finalClaimed,
        rankVal = rankVal,
        nnzV = nnzV,
        nnzR = nnzR
      }
    end

  fun factorize (sym : 'a symbolic, a : 'a M.t) : 'a factor =
    let
      val (csc, vals) = checkPatternAndExtract (sym, a, "SparseQr.factorize")
      val m = #m sym
      val n = #n sym
    in
      if m = 0 orelse n = 0 then
        {
          sym = sym,
          rColPtr = Vector.tabulate (n + 1, fn _ => 0),
          rRowIdx = Vector.fromList [],
          rVal =
            if #isComplex sym then CpxVals (RealVector.fromList [], RealVector.fromList [])
            else RealVals (RealVector.fromList []),
          vColPtr = Vector.tabulate (n + 1, fn _ => 0),
          vRowIdx = Vector.fromList [],
          vVal =
            if #isComplex sym then CpxVals (RealVector.fromList [], RealVector.fromList [])
            else RealVals (RealVector.fromList []),
          vBeta = RealVector.tabulate (n, fn _ => 0.0),
          rowPerm = Vector.tabulate (m, fn i => i),
          pivColOfRow = Vector.tabulate (m, fn _ => ~1),
          claimedCount = 0,
          rankVal = 0,
          nnzV = 0,
          nnzR = 0
        }
      else
        case vals of
          RealVals rv => factorizeReal (sym, csc, rv)
        | CpxVals (reV, imV) => factorizeCpx (sym, csc, reV, imV)
    end

  fun refactor (fac : 'a factor, a : 'a M.t) : 'a factor =
    let
      val sym = #sym fac
      val (csc, vals) = checkPatternAndExtract (sym, a, "SparseQr.refactor")
      val m = #m sym
      val n = #n sym
    in
      if m = 0 orelse n = 0 then factorize (sym, a)
      else
        case vals of
          RealVals rv => factorizeReal (sym, csc, rv)
        | CpxVals (reV, imV) => factorizeCpx (sym, csc, reV, imV)
    end

  (* ---- Orthogonal Applications (applyQ, applyQH) ---- *)

  fun validateRhsShape (dt : 'a D.dtype, expectRows : int, b : 'a T.t, who : string) : bool * int =
    let
      val () = checkSameDtype (dt, T.dtype b, who)
      val r = T.rank b
      val (is2D, kCols) =
        if r = 1 then
          if T.size b <> expectRows then
            E.fail E.DimensionMismatch
              (who ^ ": expected 1-D vector of length " ^ Int.toString expectRows
               ^ ", got " ^ Int.toString (T.size b))
          else (false, 1)
        else if r = 2 then
          case T.shape b of
            [rows, cols] =>
              if rows <> expectRows then
                E.fail E.DimensionMismatch
                  (who ^ ": expected " ^ Int.toString expectRows ^ " rows, got " ^ Int.toString rows)
              else (true, cols)
          | _ => E.fail E.DimensionMismatch (who ^ ": invalid 2-D shape")
        else
          E.fail E.DimensionMismatch
            (who ^ ": expected rank-1 or rank-2 tensor, got rank " ^ Int.toString r)
      val () = checkFiniteTensor (b, who)
    in
      (is2D, kCols)
    end

  fun applyQRealCol (fac : 'a factor, w : RealArray.array) : unit =
    let
      val n = #n (#sym fac)
      val vCp = #vColPtr fac
      val vRi = #vRowIdx fac
      val vBeta = #vBeta fac
      val vRv =
        case #vVal fac of
          RealVals rv => rv
        | CpxVals _ => E.fail E.InvalidDtype "internal real/cpx mismatch"
      fun step j =
        if j < 0 then ()
        else
          let
            val vs = Vector.sub (vCp, j)
            val ve = Vector.sub (vCp, j + 1)
            val beta = RealVector.sub (vBeta, j)
          in
            if vs < ve andalso not (Real.== (beta, 0.0)) then
              let
                fun dotLoop (p, acc) =
                  if p >= ve then acc
                  else
                    dotLoop (p + 1, acc + RealVector.sub (vRv, p) * RealArray.sub (w, Vector.sub (vRi, p)))
                val dot = dotLoop (vs, 0.0)
                val sc = beta * dot
                fun upd p =
                  if p >= ve then ()
                  else
                    let val r = Vector.sub (vRi, p)
                    in
                      RealArray.update (w, r, RealArray.sub (w, r) - sc * RealVector.sub (vRv, p));
                      upd (p + 1)
                    end
              in
                if not (Real.== (sc, 0.0)) then upd vs else ()
              end
            else ();
            step (j - 1)
          end
    in
      step (n - 1)
    end

  fun applyQHRealCol (fac : 'a factor, w : RealArray.array) : unit =
    let
      val n = #n (#sym fac)
      val vCp = #vColPtr fac
      val vRi = #vRowIdx fac
      val vBeta = #vBeta fac
      val vRv =
        case #vVal fac of
          RealVals rv => rv
        | CpxVals _ => E.fail E.InvalidDtype "internal real/cpx mismatch"
      fun step j =
        if j >= n then ()
        else
          let
            val vs = Vector.sub (vCp, j)
            val ve = Vector.sub (vCp, j + 1)
            val beta = RealVector.sub (vBeta, j)
          in
            if vs < ve andalso not (Real.== (beta, 0.0)) then
              let
                fun dotLoop (p, acc) =
                  if p >= ve then acc
                  else
                    dotLoop (p + 1, acc + RealVector.sub (vRv, p) * RealArray.sub (w, Vector.sub (vRi, p)))
                val dot = dotLoop (vs, 0.0)
                val sc = beta * dot
                fun upd p =
                  if p >= ve then ()
                  else
                    let val r = Vector.sub (vRi, p)
                    in
                      RealArray.update (w, r, RealArray.sub (w, r) - sc * RealVector.sub (vRv, p));
                      upd (p + 1)
                    end
              in
                if not (Real.== (sc, 0.0)) then upd vs else ()
              end
            else ();
            step (j + 1)
          end
    in
      step 0
    end

  fun applyQCpxCol (fac : 'a factor, wRe : RealArray.array, wIm : RealArray.array) : unit =
    let
      val n = #n (#sym fac)
      val vCp = #vColPtr fac
      val vRi = #vRowIdx fac
      val vBeta = #vBeta fac
      val (vRe, vIm) =
        case #vVal fac of
          CpxVals p => p
        | RealVals _ => E.fail E.InvalidDtype "internal real/cpx mismatch"
      fun step j =
        if j < 0 then ()
        else
          let
            val vs = Vector.sub (vCp, j)
            val ve = Vector.sub (vCp, j + 1)
            val beta = RealVector.sub (vBeta, j)
          in
            if vs < ve andalso not (Real.== (beta, 0.0)) then
              let
                fun dotLoop (p, accR, accI) =
                  if p >= ve then (accR, accI)
                  else
                    let
                      val r = Vector.sub (vRi, p)
                      val vr = RealVector.sub (vRe, p)
                      val vi = RealVector.sub (vIm, p)
                      val wr = RealArray.sub (wRe, r)
                      val wi = RealArray.sub (wIm, r)
                    in
                      dotLoop (p + 1, accR + vr * wr + vi * wi, accI + vr * wi - vi * wr)
                    end
                val (dr, di) = dotLoop (vs, 0.0, 0.0)
                val sr = beta * dr
                val si = beta * di
                fun upd p =
                  if p >= ve then ()
                  else
                    let
                      val r = Vector.sub (vRi, p)
                      val vr = RealVector.sub (vRe, p)
                      val vi = RealVector.sub (vIm, p)
                    in
                      RealArray.update (wRe, r, RealArray.sub (wRe, r) - (sr * vr - si * vi));
                      RealArray.update (wIm, r, RealArray.sub (wIm, r) - (sr * vi + si * vr));
                      upd (p + 1)
                    end
              in
                if not (Real.== (sr, 0.0)) orelse not (Real.== (si, 0.0)) then upd vs else ()
              end
            else ();
            step (j - 1)
          end
    in
      step (n - 1)
    end

  fun applyQHCpxCol (fac : 'a factor, wRe : RealArray.array, wIm : RealArray.array) : unit =
    let
      val n = #n (#sym fac)
      val vCp = #vColPtr fac
      val vRi = #vRowIdx fac
      val vBeta = #vBeta fac
      val (vRe, vIm) =
        case #vVal fac of
          CpxVals p => p
        | RealVals _ => E.fail E.InvalidDtype "internal real/cpx mismatch"
      fun step j =
        if j >= n then ()
        else
          let
            val vs = Vector.sub (vCp, j)
            val ve = Vector.sub (vCp, j + 1)
            val beta = RealVector.sub (vBeta, j)
          in
            if vs < ve andalso not (Real.== (beta, 0.0)) then
              let
                fun dotLoop (p, accR, accI) =
                  if p >= ve then (accR, accI)
                  else
                    let
                      val r = Vector.sub (vRi, p)
                      val vr = RealVector.sub (vRe, p)
                      val vi = RealVector.sub (vIm, p)
                      val wr = RealArray.sub (wRe, r)
                      val wi = RealArray.sub (wIm, r)
                    in
                      dotLoop (p + 1, accR + vr * wr + vi * wi, accI + vr * wi - vi * wr)
                    end
                val (dr, di) = dotLoop (vs, 0.0, 0.0)
                val sr = beta * dr
                val si = beta * di
                fun upd p =
                  if p >= ve then ()
                  else
                    let
                      val r = Vector.sub (vRi, p)
                      val vr = RealVector.sub (vRe, p)
                      val vi = RealVector.sub (vIm, p)
                    in
                      RealArray.update (wRe, r, RealArray.sub (wRe, r) - (sr * vr - si * vi));
                      RealArray.update (wIm, r, RealArray.sub (wIm, r) - (sr * vi + si * vr));
                      upd (p + 1)
                    end
              in
                if not (Real.== (sr, 0.0)) orelse not (Real.== (si, 0.0)) then upd vs else ()
              end
            else ();
            step (j + 1)
          end
    in
      step 0
    end

  fun applyQInternal (fac : 'a factor, x : 'a T.t, conjTrans : bool, who : string) : 'a T.t =
    let
      val sym = #sym fac
      val dt = #dtype sym
      val m = #m sym
      val (is2D, kCols) = validateRhsShape (dt, m, x, who)
      val outShape = if is2D then [m, kCols] else [m]
      val rowPerm = #rowPerm fac
    in
      if m = 0 orelse kCols = 0 then T.zeros dt outShape
      else if not (#isComplex sym) then
        let
          val xF64 =
            case DT.pack (T.contiguous x) of
              DT.F64 tf => tf
            | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous x)))
          val xRv = T.toRealVector xF64
          val outArr = RealArray.array (m * kCols, 0.0)
          val w = RealArray.array (m, 0.0)
          fun colLoop j =
            if j >= kCols then ()
            else
              let
                val () =
                  if conjTrans then
                    let
                      fun cpIn i =
                        if i >= m then ()
                        else (RealArray.update (w, i, RealVector.sub (xRv, i * kCols + j)); cpIn (i + 1))
                      val () = cpIn 0
                      val () = applyQHRealCol (fac, w)
                      fun cpOut r =
                        if r >= m then ()
                        else (RealArray.update (outArr, r * kCols + j, RealArray.sub (w, Vector.sub (rowPerm, r)));
                              cpOut (r + 1))
                    in
                      cpOut 0
                    end
                  else
                    let
                      fun cpIn r =
                        if r >= m then ()
                        else (RealArray.update (w, Vector.sub (rowPerm, r), RealVector.sub (xRv, r * kCols + j));
                              cpIn (r + 1))
                      val () = cpIn 0
                      val () = applyQRealCol (fac, w)
                      fun cpOut i =
                        if i >= m then ()
                        else (RealArray.update (outArr, i * kCols + j, RealArray.sub (w, i));
                              cpOut (i + 1))
                    in
                      cpOut 0
                    end
              in
                colLoop (j + 1)
              end
          val () = colLoop 0
          val resF64 = T.fromRealVector (outShape, RealArray.vector outArr)
        in
          if sameDtypeId (D.id dt, D.F64) then DT.unpackExn dt (DT.F64 resF64)
          else T.cast dt resF64
        end
      else
        let
          val xC128 =
            case DT.pack (T.contiguous x) of
              DT.C128 tc => tc
            | _ => DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.contiguous x)))
          val xCv = T.toVector xC128
          val outArr = Array.array (m * kCols, {re = 0.0, im = 0.0})
          val wRe = RealArray.array (m, 0.0)
          val wIm = RealArray.array (m, 0.0)
          fun colLoop j =
            if j >= kCols then ()
            else
              let
                val () =
                  if conjTrans then
                    let
                      fun cpIn i =
                        if i >= m then ()
                        else
                          let val {re, im} = Vector.sub (xCv, i * kCols + j)
                          in
                            RealArray.update (wRe, i, re);
                            RealArray.update (wIm, i, im);
                            cpIn (i + 1)
                          end
                      val () = cpIn 0
                      val () = applyQHCpxCol (fac, wRe, wIm)
                      fun cpOut r =
                        if r >= m then ()
                        else
                          let val pr = Vector.sub (rowPerm, r)
                          in
                            Array.update (outArr, r * kCols + j,
                              {re = RealArray.sub (wRe, pr), im = RealArray.sub (wIm, pr)});
                            cpOut (r + 1)
                          end
                    in
                      cpOut 0
                    end
                  else
                    let
                      fun cpIn r =
                        if r >= m then ()
                        else
                          let
                            val {re, im} = Vector.sub (xCv, r * kCols + j)
                            val pr = Vector.sub (rowPerm, r)
                          in
                            RealArray.update (wRe, pr, re);
                            RealArray.update (wIm, pr, im);
                            cpIn (r + 1)
                          end
                      val () = cpIn 0
                      val () = applyQCpxCol (fac, wRe, wIm)
                      fun cpOut i =
                        if i >= m then ()
                        else (Array.update (outArr, i * kCols + j,
                                {re = RealArray.sub (wRe, i), im = RealArray.sub (wIm, i)});
                              cpOut (i + 1))
                    in
                      cpOut 0
                    end
              in
                colLoop (j + 1)
              end
          val () = colLoop 0
          val resC128 = T.fromVector D.c128 (outShape, Array.vector outArr)
        in
          if sameDtypeId (D.id dt, D.C128) then DT.unpackExn dt (DT.C128 resC128)
          else T.cast dt resC128
        end
    end

  fun applyQ (fac : 'a factor, x : 'a T.t) : 'a T.t =
    applyQInternal (fac, x, false, "SparseQr.applyQ")

  fun applyQH (fac : 'a factor, y : 'a T.t) : 'a T.t =
    applyQInternal (fac, y, true, "SparseQr.applyQH")

  (* ---- Factor Queries ---- *)

  fun rFactor (fac : 'a factor) : 'a M.t =
    let
      val sym = #sym fac
      val dt = #dtype sym
      val m = #m sym
      val n = #n sym
      val cp = #rColPtr fac
      val ri = #rRowIdx fac
      val nnz = #nnzR fac
    in
      case #rVal fac of
        RealVals rv =>
          if sameDtypeId (D.id dt, D.F64) then
            let
              val r64 = M.fromCscReal {rows = m, cols = n, colPtr = cp, rowIdx = ri, values = rv}
            in
              M.cast dt r64
            end
          else
            let
              val tf = T.fromRealVector ([nnz], rv)
              val tv = T.toVector (T.cast dt tf)
            in
              M.fromCsc dt {rows = m, cols = n, colPtr = cp, rowIdx = ri, values = tv}
            end
      | CpxVals (reV, imV) =>
          let
            val cv = Vector.tabulate (nnz, fn i =>
              {re = RealVector.sub (reV, i), im = RealVector.sub (imV, i)})
            val tc = T.fromVector D.c128 ([nnz], cv)
          in
            if sameDtypeId (D.id dt, D.C128) then
              let val c128Mat = M.fromCsc D.c128 {rows = m, cols = n, colPtr = cp, rowIdx = ri, values = cv}
              in M.cast dt c128Mat end
            else
              let val tv = T.toVector (T.cast dt tc)
              in M.fromCsc dt {rows = m, cols = n, colPtr = cp, rowIdx = ri, values = tv} end
          end
    end

  fun colPerm (fac : 'a factor) : int vector = #colPerm (#sym fac)

  fun rank (fac : 'a factor) : int = #rankVal fac

  fun nnzFactor (fac : 'a factor) : {v : int, r : int} =
    {v = #nnzV fac, r = #nnzR fac}

  (* ---- Triangular Solves (Least Squares & Min-Norm) ---- *)

  fun solve (fac : 'a factor, b : 'a T.t) : 'a T.t =
    let
      val sym = #sym fac
      val dt = #dtype sym
      val m = #m sym
      val n = #n sym
      val (is2D, kCols) = validateRhsShape (dt, m, b, "SparseQr.solve")
      val minDim = Int.min (m, n)
      val () =
        if #rankVal fac < minDim then
          E.fail E.SingularMatrix
            ("SparseQr.solve: matrix is rank-deficient (rank "
             ^ Int.toString (#rankVal fac) ^ " < " ^ Int.toString minDim ^ ")")
        else ()
      val outShape = if is2D then [n, kCols] else [n]
    in
      if n = 0 orelse kCols = 0 then T.zeros dt outShape
      else if m = 0 then T.zeros dt outShape
      else
        let
          val qhb = applyQH (fac, b)
          val cp = #rColPtr fac
          val ri = #rRowIdx fac
          val pivCol = #pivColOfRow fac
          val colP = #colPerm sym
          val rowLimit = #claimedCount fac
        in
          if not (#isComplex sym) then
            let
              val cF64 =
                case DT.pack (T.contiguous qhb) of
                  DT.F64 tf => tf
                | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous qhb)))
              val cRv = T.toRealVector cF64
              val rRv =
                case #rVal fac of
                  RealVals rv => rv
                | CpxVals _ => E.fail E.InvalidDtype "internal real/cpx mismatch"
              val outArr = RealArray.array (n * kCols, 0.0)
              val work = RealArray.array (m, 0.0)
              val zArr = RealArray.array (n, 0.0)
              fun solveCol j =
                if j >= kCols then ()
                else
                  let
                    fun cpC i =
                      if i >= m then ()
                      else (RealArray.update (work, i, RealVector.sub (cRv, i * kCols + j)); cpC (i + 1))
                    val () = cpC 0
                    fun zeroZ k = if k >= n then () else (RealArray.update (zArr, k, 0.0); zeroZ (k + 1))
                    val () = zeroZ 0
                    fun back r =
                      if r < 0 then ()
                      else
                        let
                          val k = Vector.sub (pivCol, r)
                          val cs = Vector.sub (cp, k)
                          val ce = Vector.sub (cp, k + 1)
                          val diagPos = ce - 1
                          val diagVal = RealVector.sub (rRv, diagPos)
                          val () =
                            if Real.== (diagVal, 0.0) then
                              E.fail E.SingularMatrix "SparseQr.solve: zero diagonal in R"
                            else ()
                          val zk = RealArray.sub (work, r) / diagVal
                          val () = RealArray.update (zArr, k, zk)
                          fun elim p =
                            if p >= diagPos then ()
                            else
                              let val row = Vector.sub (ri, p)
                              in
                                RealArray.update (work, row,
                                  RealArray.sub (work, row) - RealVector.sub (rRv, p) * zk);
                                elim (p + 1)
                              end
                        in
                          elim cs;
                          back (r - 1)
                        end
                    val () = back (rowLimit - 1)
                    fun permOut k =
                      if k >= n then ()
                      else
                        (RealArray.update (outArr, Vector.sub (colP, k) * kCols + j, RealArray.sub (zArr, k));
                         permOut (k + 1))
                  in
                    permOut 0;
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
              val cC128 =
                case DT.pack (T.contiguous qhb) of
                  DT.C128 tc => tc
                | _ => DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.contiguous qhb)))
              val cCv = T.toVector cC128
              val (rRe, rIm) =
                case #rVal fac of
                  CpxVals p => p
                | RealVals _ => E.fail E.InvalidDtype "internal real/cpx mismatch"
              val outArr = Array.array (n * kCols, {re = 0.0, im = 0.0})
              val wRe = RealArray.array (m, 0.0)
              val wIm = RealArray.array (m, 0.0)
              val zRe = RealArray.array (n, 0.0)
              val zIm = RealArray.array (n, 0.0)
              fun solveCol j =
                if j >= kCols then ()
                else
                  let
                    fun cpC i =
                      if i >= m then ()
                      else
                        let val {re, im} = Vector.sub (cCv, i * kCols + j)
                        in
                          RealArray.update (wRe, i, re);
                          RealArray.update (wIm, i, im);
                          cpC (i + 1)
                        end
                    val () = cpC 0
                    fun zeroZ k =
                      if k >= n then ()
                      else (RealArray.update (zRe, k, 0.0);
                            RealArray.update (zIm, k, 0.0);
                            zeroZ (k + 1))
                    val () = zeroZ 0
                    fun back r =
                      if r < 0 then ()
                      else
                        let
                          val k = Vector.sub (pivCol, r)
                          val cs = Vector.sub (cp, k)
                          val ce = Vector.sub (cp, k + 1)
                          val diagPos = ce - 1
                          val dr = RealVector.sub (rRe, diagPos)
                          val di = RealVector.sub (rIm, diagPos)
                          val () =
                            if Real.== (dr, 0.0) andalso Real.== (di, 0.0) then
                              E.fail E.SingularMatrix "SparseQr.solve: zero diagonal in R"
                            else ()
                          val (zkr, zki) = cDiv (RealArray.sub (wRe, r), RealArray.sub (wIm, r), dr, di)
                          val () = RealArray.update (zRe, k, zkr)
                          val () = RealArray.update (zIm, k, zki)
                          fun elim p =
                            if p >= diagPos then ()
                            else
                              let
                                val row = Vector.sub (ri, p)
                                val rr = RealVector.sub (rRe, p)
                                val riVal = RealVector.sub (rIm, p)
                              in
                                RealArray.update (wRe, row,
                                  RealArray.sub (wRe, row) - (rr * zkr - riVal * zki));
                                RealArray.update (wIm, row,
                                  RealArray.sub (wIm, row) - (rr * zki + riVal * zkr));
                                elim (p + 1)
                              end
                        in
                          elim cs;
                          back (r - 1)
                        end
                    val () = back (rowLimit - 1)
                    fun permOut k =
                      if k >= n then ()
                      else
                        (Array.update (outArr, Vector.sub (colP, k) * kCols + j,
                           {re = RealArray.sub (zRe, k), im = RealArray.sub (zIm, k)});
                         permOut (k + 1))
                  in
                    permOut 0;
                    solveCol (j + 1)
                  end
              val () = solveCol 0
              val resC128 = T.fromVector D.c128 (outShape, Array.vector outArr)
            in
              if sameDtypeId (D.id dt, D.C128) then DT.unpackExn dt (DT.C128 resC128)
              else T.cast dt resC128
            end
        end
    end

  fun solveLeastSquares (opts : options) (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val dt = M.dtype a
      val _ = classifyDtype dt
      val m = M.rows a
      val n = M.cols a
      val () =
        if m < n then
          E.fail E.DimensionMismatch
            ("SparseQr.solveLeastSquares: requires rows >= cols, got "
             ^ Int.toString m ^ " x " ^ Int.toString n)
        else ()
      val _ = validateRhsShape (dt, m, b, "SparseQr.solveLeastSquares")
      val sym = analyze opts a
      val fac = factorize (sym, a)
    in
      solve (fac, b)
    end

  fun solveMinNorm (opts : options) (a : 'a M.t, b : 'a T.t) : 'a T.t =
    let
      val dt = M.dtype a
      val (isComplex, _) = classifyDtype dt
      val m = M.rows a
      val n = M.cols a
      val () =
        if m > n then
          E.fail E.DimensionMismatch
            ("SparseQr.solveMinNorm: requires rows <= cols, got "
             ^ Int.toString m ^ " x " ^ Int.toString n)
        else ()
      val (is2D, kCols) = validateRhsShape (dt, m, b, "SparseQr.solveMinNorm")
      val outShape = if is2D then [n, kCols] else [n]
    in
      if n = 0 orelse kCols = 0 then T.zeros dt outShape
      else if m = 0 then
        let
          val () = validateOptions opts
          val () = checkFiniteValues (a, "SparseQr.solveMinNorm")
        in
          T.zeros dt outShape
        end
      else
        let
          (* Factorize A^H P = Q R where A^H is n x m (n >= m), so R[0..m-1, 0..m-1] is upper triangular.
             Then A = P R^H Q^H, so x = Q [y; 0] with R_1^H y = P^T b is the minimum-norm solution. *)
          val ah = M.adjoint a
          val symAH = analyze opts ah
          val facAH = factorize (symAH, ah)
          val () =
            if #rankVal facAH < m then
              E.fail E.SingularMatrix
                ("SparseQr.solveMinNorm: matrix is rank-deficient (rank "
                 ^ Int.toString (#rankVal facAH) ^ " < " ^ Int.toString m ^ ")")
            else ()
          val cp = #rColPtr facAH
          val ri = #rRowIdx facAH
          val colP = #colPerm symAH
          val yPadShape = if is2D then [n, kCols] else [n]
        in
          if not isComplex then
            let
              val bF64 =
                case DT.pack (T.contiguous b) of
                  DT.F64 tf => tf
                | _ => DT.unpackExn D.f64 (DT.pack (T.cast D.f64 (T.contiguous b)))
              val bRv = T.toRealVector bF64
              val rRv =
                case #rVal facAH of
                  RealVals rv => rv
                | CpxVals _ => E.fail E.InvalidDtype "internal real/cpx mismatch"
              val yPad = RealArray.array (n * kCols, 0.0)
              fun solveCol j =
                if j >= kCols then ()
                else
                  let
                    fun fwd k =
                      if k >= m then ()
                      else
                        let
                          val cs = Vector.sub (cp, k)
                          val ce = Vector.sub (cp, k + 1)
                          val diagPos = ce - 1
                          val diagVal = RealVector.sub (rRv, diagPos)
                          val () =
                            if Real.== (diagVal, 0.0) then
                              E.fail E.SingularMatrix "SparseQr.solveMinNorm: zero diagonal in R"
                            else ()
                          fun dot (p, acc) =
                            if p >= diagPos then acc
                            else
                              let val row = Vector.sub (ri, p)
                              in
                                dot (p + 1, acc + RealVector.sub (rRv, p) * RealArray.sub (yPad, row * kCols + j))
                              end
                          val rhs = RealVector.sub (bRv, Vector.sub (colP, k) * kCols + j)
                          val yk = (rhs - dot (cs, 0.0)) / diagVal
                        in
                          RealArray.update (yPad, k * kCols + j, yk);
                          fwd (k + 1)
                        end
                  in
                    fwd 0;
                    solveCol (j + 1)
                  end
              val () = solveCol 0
              val yTenF64 = T.fromRealVector (yPadShape, RealArray.vector yPad)
              val yTen =
                if sameDtypeId (D.id dt, D.F64) then DT.unpackExn dt (DT.F64 yTenF64)
                else T.cast dt yTenF64
            in
              applyQ (facAH, yTen)
            end
          else
            let
              val bC128 =
                case DT.pack (T.contiguous b) of
                  DT.C128 tc => tc
                | _ => DT.unpackExn D.c128 (DT.pack (T.cast D.c128 (T.contiguous b)))
              val bCv = T.toVector bC128
              val (rRe, rIm) =
                case #rVal facAH of
                  CpxVals p => p
                | RealVals _ => E.fail E.InvalidDtype "internal real/cpx mismatch"
              val yPad = Array.array (n * kCols, {re = 0.0, im = 0.0})
              fun solveCol j =
                if j >= kCols then ()
                else
                  let
                    fun fwd k =
                      if k >= m then ()
                      else
                        let
                          val cs = Vector.sub (cp, k)
                          val ce = Vector.sub (cp, k + 1)
                          val diagPos = ce - 1
                          (* R^H has conjugate of R *)
                          val dr = RealVector.sub (rRe, diagPos)
                          val di = ~ (RealVector.sub (rIm, diagPos))
                          val () =
                            if Real.== (dr, 0.0) andalso Real.== (di, 0.0) then
                              E.fail E.SingularMatrix "SparseQr.solveMinNorm: zero diagonal in R"
                            else ()
                          fun dot (p, accR, accI) =
                            if p >= diagPos then (accR, accI)
                            else
                              let
                                val row = Vector.sub (ri, p)
                                val rr = RealVector.sub (rRe, p)
                                val riConj = ~ (RealVector.sub (rIm, p))
                                val {re = yr, im = yi} = Array.sub (yPad, row * kCols + j)
                              in
                                dot (p + 1, accR + rr * yr - riConj * yi, accI + rr * yi + riConj * yr)
                              end
                          val (sumR, sumI) = dot (cs, 0.0, 0.0)
                          val {re = br, im = bi} = Vector.sub (bCv, Vector.sub (colP, k) * kCols + j)
                          val (ykr, yki) = cDiv (br - sumR, bi - sumI, dr, di)
                        in
                          Array.update (yPad, k * kCols + j, {re = ykr, im = yki});
                          fwd (k + 1)
                        end
                  in
                    fwd 0;
                    solveCol (j + 1)
                  end
              val () = solveCol 0
              val yTenC128 = T.fromVector D.c128 (yPadShape, Array.vector yPad)
              val yTen =
                if sameDtypeId (D.id dt, D.C128) then DT.unpackExn dt (DT.C128 yTenC128)
                else T.cast dt yTenC128
            in
              applyQ (facAH, yTen)
            end
        end
    end
end
