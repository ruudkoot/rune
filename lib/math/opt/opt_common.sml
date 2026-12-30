(* Private shared numerical, sparse, validation, and linear-algebra helpers
   for `lib/math/opt`. Not exported from the library boundary. *)
structure OptCommon =
struct
  structure E = OptError
  structure L = OptLimits

  val eps : real = FloatConst.machineEps
  val sqrtEps : real = Math.sqrt eps
  val cbrtEps : real = Math.pow (eps, 1.0 / 3.0)
  val inf : real = Real.posInf
  val negInf : real = Real.negInf

  fun isPosInf (x : real) : bool =
    not (Real.isNan x) andalso not (Real.isFinite x) andalso x > 0.0

  fun isNegInf (x : real) : bool =
    not (Real.isNan x) andalso not (Real.isFinite x) andalso x < 0.0

  fun checkFinite (label : string, x : real) : unit =
    if Real.isFinite x then ()
    else E.fail (E.NonFiniteInput, label ^ " must be finite")

  fun checkFiniteVec (label : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else E.fail (E.NonFiniteInput, label ^ " contains non-finite entry at index " ^ Int.toString i)
    in
      loop 0
    end

  fun checkNotNanVec (label : string, v : RealVector.vector) : unit =
    let
      val n = RealVector.length v
      fun loop i =
        if i >= n then ()
        else if not (Real.isNan (RealVector.sub (v, i))) then loop (i + 1)
        else E.fail (E.NonFiniteInput, label ^ " contains NaN at index " ^ Int.toString i)
    in
      loop 0
    end

  fun checkBoundPair (label : string, lo : real, hi : real) : unit =
    if Real.isNan lo orelse Real.isNan hi then
      E.fail (E.NonFiniteInput, label ^ " bound contains NaN")
    else if isPosInf lo then
      E.fail (E.InvalidModel, label ^ " lower bound cannot be +inf")
    else if isNegInf hi then
      E.fail (E.InvalidModel, label ^ " upper bound cannot be -inf")
    else ()

  fun checkBoundVecs (label : string, lo : RealVector.vector, hi : RealVector.vector, n : int) : unit =
    if RealVector.length lo <> n orelse RealVector.length hi <> n then
      E.fail (E.ShapeMismatch, label ^ " bound vectors must have length " ^ Int.toString n)
    else
      let
        fun loop i =
          if i >= n then ()
          else (checkBoundPair (label ^ "[" ^ Int.toString i ^ "]",
                  RealVector.sub (lo, i), RealVector.sub (hi, i));
                loop (i + 1))
      in
        loop 0
      end

  fun checkFiniteSparse (label : string, a : SparseMat.f64) : unit =
    checkFiniteVec (label, SparseMat.valuesReal a)

  fun checkFiniteTensor (label : string, t : Tensor.f64) : unit =
    checkFiniteVec (label, Tensor.toRealVector t)

  fun toSparseLimits (lim : L.t) : SparseLimits.t =
    let
      val maxDim = Int.max (Int.max (#maxVars lim, #maxCons lim) * 4 + 16, 64)
      val maxNnz = Int.max (#maxNnz lim * 4 + 64, 1024)
      val maxFactorNnz = Int.max (maxNnz * 8, 8192)
    in
      { maxDim = maxDim,
        maxNnz = maxNnz,
        maxFactorNnz = maxFactorNnz,
        maxDenseBytes = IntInf.max (#maxBytes lim, IntInf.fromInt (16 * 1024 * 1024)),
        maxFormatBytes = #maxBytes lim,
        maxTensorRank = 8,
        maxBlockSize = Int.max (#maxSdpDim lim, 64) }
    end

  fun dot (a : RealVector.vector, b : RealVector.vector) : real =
    let
      val n = RealVector.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealVector.sub (a, i) * RealVector.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun dotArr (a : RealArray.array, b : RealArray.array) : real =
    let
      val n = RealArray.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealArray.sub (a, i) * RealArray.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun dotArrVec (a : RealArray.array, b : RealVector.vector) : real =
    let
      val n = RealArray.length a
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + RealArray.sub (a, i) * RealVector.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun norm2 (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun maxAbs (i, mx) =
        if i >= n then mx
        else maxAbs (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
      val s = maxAbs (0, 0.0)
    in
      if Real.== (s, 0.0) then 0.0
      else
        let
          fun loop (i, acc) =
            if i >= n then s * Math.sqrt acc
            else
              let val d = RealVector.sub (v, i) / s
              in loop (i + 1, acc + d * d) end
        in
          loop (0, 0.0)
        end
    end

  fun norm2Arr (v : RealArray.array) : real =
    let
      val n = RealArray.length v
      fun maxAbs (i, mx) =
        if i >= n then mx
        else maxAbs (i + 1, Real.max (mx, Real.abs (RealArray.sub (v, i))))
      val s = maxAbs (0, 0.0)
    in
      if Real.== (s, 0.0) then 0.0
      else
        let
          fun loop (i, acc) =
            if i >= n then s * Math.sqrt acc
            else
              let val d = RealArray.sub (v, i) / s
              in loop (i + 1, acc + d * d) end
        in
          loop (0, 0.0)
        end
    end

  fun normInf (v : RealVector.vector) : real =
    let
      val n = RealVector.length v
      fun loop (i, mx) =
        if i >= n then mx
        else loop (i + 1, Real.max (mx, Real.abs (RealVector.sub (v, i))))
    in
      loop (0, 0.0)
    end

  fun normInfArr (v : RealArray.array) : real =
    let
      val n = RealArray.length v
      fun loop (i, mx) =
        if i >= n then mx
        else loop (i + 1, Real.max (mx, Real.abs (RealArray.sub (v, i))))
    in
      loop (0, 0.0)
    end

  fun zerosVec (n : int) : RealVector.vector =
    RealVector.tabulate (n, fn _ => 0.0)

  fun vecToArr (v : RealVector.vector) : RealArray.array =
    RealArray.tabulate (RealVector.length v, fn i => RealVector.sub (v, i))

  fun copyArr (a : RealArray.array) : RealArray.array =
    RealArray.tabulate (RealArray.length a, fn i => RealArray.sub (a, i))

  fun vecToTensor1 (v : RealVector.vector) : Tensor.f64 =
    Tensor.fromRealVector ([RealVector.length v], v)

  fun tensor1ToVec (t : Tensor.f64) : RealVector.vector =
    Tensor.toRealVector t

  fun matToDenseVec (m : int, n : int, a : SparseMat.f64) : RealVector.vector =
    let
      val arr = RealArray.array (m * n, 0.0)
      val csr = SparseMat.toCsr a
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val vv = SparseMat.valuesReal csr
      fun rowLoop r =
        if r >= m then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            val base = r * n
            fun colLoop p =
              if p >= e then ()
              else
                (RealArray.update (arr, base + Vector.sub (ci, p),
                   RealArray.sub (arr, base + Vector.sub (ci, p)) + RealVector.sub (vv, p));
                 colLoop (p + 1))
          in
            colLoop s;
            rowLoop (r + 1)
          end
    in
      rowLoop 0;
      RealArray.vector arr
    end

  fun matToTensor2 (a : SparseMat.f64) : Tensor.f64 =
    let
      val (m, n) = SparseMat.shape a
    in
      Tensor.fromRealVector ([m, n], matToDenseVec (m, n, a))
    end

  fun denseMatVec (m : int, n : int, mat : RealVector.vector, x : RealVector.vector) : RealVector.vector =
    RealVector.tabulate (m, fn i =>
      let
        val base = i * n
        fun loop (j, acc) =
          if j >= n then acc
          else loop (j + 1, acc + RealVector.sub (mat, base + j) * RealVector.sub (x, j))
      in
        loop (0, 0.0)
      end)

  fun denseMatVecT (m : int, n : int, mat : RealVector.vector, y : RealVector.vector) : RealVector.vector =
    let
      val out = RealArray.array (n, 0.0)
      fun rowLoop i =
        if i >= m then ()
        else
          let
            val yi = RealVector.sub (y, i)
            val base = i * n
            fun colLoop j =
              if j >= n then ()
              else
                (RealArray.update (out, j,
                   RealArray.sub (out, j) + RealVector.sub (mat, base + j) * yi);
                 colLoop (j + 1))
          in
            if Real.!= (yi, 0.0) then colLoop 0 else ();
            rowLoop (i + 1)
          end
    in
      rowLoop 0;
      RealArray.vector out
    end

  fun spmvSafe (a : SparseMat.f64, x : RealVector.vector) : RealVector.vector =
    let
      val (m, n) = SparseMat.shape a
    in
      if m = 0 then zerosVec 0
      else if n = 0 then zerosVec m
      else SparseMat.matVecReal (a, x)
    end

  fun spmvTSafe (a : SparseMat.f64, y : RealVector.vector) : RealVector.vector =
    let
      val (m, n) = SparseMat.shape a
    in
      if n = 0 then zerosVec 0
      else if m = 0 then zerosVec n
      else SparseMat.matVecTReal (a, y)
    end

  (* Symmetrize a sparse matrix: 0.5 * (H + H^T), canonical CSR. *)
  fun symmetrizeSparse (h : SparseMat.f64) : SparseMat.f64 =
    let
      val (n1, n2) = SparseMat.shape h
      val () =
        if n1 <> n2 then E.fail (E.ShapeMismatch, "symmetric matrix must be square")
        else ()
      val csr = SparseMat.toCsr h
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val vv = SparseMat.valuesReal csr
      fun collectRow (r, acc) =
        if r >= n1 then acc
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun colLoop (p, a) =
              if p >= e then a
              else
                let
                  val c = Vector.sub (ci, p)
                  val v = RealVector.sub (vv, p)
                in
                  if c = r then colLoop (p + 1, (r, r, v) :: a)
                  else colLoop (p + 1, (r, c, 0.5 * v) :: (c, r, 0.5 * v) :: a)
                end
          in
            collectRow (r + 1, colLoop (s, acc))
          end
      val entries = collectRow (0, [])
    in
      SparseMat.fromTriplets TensorDtype.f64 {rows = n1, cols = n1, entries = entries}
    end

  (* Extract all nonzeros from a sparse matrix as (row, col, val) list. *)
  fun sparseToTriplets (a : SparseMat.f64) : (int * int * real) list =
    let
      val csr = SparseMat.toCsr a
      val m = SparseMat.rows csr
      val rp = SparseMat.rowPtr csr
      val ci = SparseMat.colIdx csr
      val vv = SparseMat.valuesReal csr
      fun rowLoop (r, acc) =
        if r >= m then List.rev acc
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun colLoop (p, a2) =
              if p >= e then a2
              else colLoop (p + 1, (r, Vector.sub (ci, p), RealVector.sub (vv, p)) :: a2)
          in
            rowLoop (r + 1, colLoop (s, acc))
          end
    in
      rowLoop (0, [])
    end

  (* Symmetrize a square dense [n, n] tensor. *)
  fun symmetrizeTensor (m : Tensor.f64) : Tensor.f64 =
    case Tensor.shape m of
      [n1, n2] =>
        if n1 <> n2 then E.fail (E.ShapeMismatch, "symmetric matrix must be square")
        else
          let
            val v = Tensor.toRealVector m
            val out = RealArray.array (n1 * n1, 0.0)
            fun loopI i =
              if i >= n1 then ()
              else
                let
                  fun loopJ j =
                    if j >= n1 then ()
                    else
                      let
                        val aij = RealVector.sub (v, i * n1 + j)
                        val aji = RealVector.sub (v, j * n1 + i)
                        val avg = 0.5 * (aij + aji)
                      in
                        RealArray.update (out, i * n1 + j, avg);
                        RealArray.update (out, j * n1 + i, avg);
                        loopJ (j + 1)
                      end
                in
                  loopJ i;
                  loopI (i + 1)
                end
          in
            loopI 0;
            Tensor.fromRealVector ([n1, n1], RealArray.vector out)
          end
    | _ => E.fail (E.ShapeMismatch, "expected 2-D square tensor")

  (* Dense matrix-matrix product C = A (m x k) * B (k x n) over flat row-major RealVectors. *)
  fun denseMatMul (m : int, k : int, n : int, a : RealVector.vector, b : RealVector.vector) : RealVector.vector =
    let
      val out = RealArray.array (m * n, 0.0)
      fun loopI i =
        if i >= m then ()
        else
          let
            val aBase = i * k
            val cBase = i * n
            fun loopP p =
              if p >= k then ()
              else
                let
                  val aip = RealVector.sub (a, aBase + p)
                  val bBase = p * n
                  fun loopJ j =
                    if j >= n then ()
                    else
                      (RealArray.update (out, cBase + j,
                         RealArray.sub (out, cBase + j) + aip * RealVector.sub (b, bBase + j));
                       loopJ (j + 1))
                in
                  if Real.!= (aip, 0.0) then loopJ 0 else ();
                  loopP (p + 1)
                end
          in
            loopP 0;
            loopI (i + 1)
          end
    in
      loopI 0;
      RealArray.vector out
    end

  (* Dense symmetric inner product <A, B> = sum_{i,j} A[i,j] B[i,j] for n x n flat vectors. *)
  fun matInner (a : RealVector.vector, b : RealVector.vector) : real = dot (a, b)

  (* Solve dense square linear system A x = b via Lapack.solve with graceful error mapping. *)
  fun denseSolve (n : int, aVec : RealVector.vector, bVec : RealVector.vector) : RealVector.vector option =
    if n = 0 then SOME (zerosVec 0)
    else
      let
        val aT = Tensor.fromRealVector ([n, n], aVec)
        val bT = Tensor.fromRealVector ([n], bVec)
        val xT = Lapack.solve (aT, bT)
        val xV = Tensor.toRealVector xT
        fun allFin i =
          if i >= n then true
          else if Real.isFinite (RealVector.sub (xV, i)) then allFin (i + 1)
          else false
      in
        if allFin 0 then SOME xV else NONE
      end
      handle _ => NONE

  (* Solve SPD dense linear system A x = b via Lapack.cholesky, with optional diagonal shift fallback. *)
  fun denseCholeskySolve (n : int, aVec : RealVector.vector, bVec : RealVector.vector) : RealVector.vector option =
    if n = 0 then SOME (zerosVec 0)
    else
      let
        val aT = Tensor.fromRealVector ([n, n], aVec)
        val lT = Lapack.cholesky {uplo = Lapack.Lower} aT
        val bT = Tensor.fromRealVector ([n, 1], bVec)
        val xT = Lapack.choleskySolve {uplo = Lapack.Lower} (lT, bT)
        val xV = Tensor.toRealVector xT
        fun allFin i =
          if i >= n then true
          else if Real.isFinite (RealVector.sub (xV, i)) then allFin (i + 1)
          else false
      in
        if allFin 0 then SOME xV else NONE
      end
      handle _ => NONE

  (* Add diagonal regularization delta * I to flat n x n row-major vector. *)
  fun addDiag (n : int, aVec : RealVector.vector, delta : real) : RealVector.vector =
    let
      val arr = vecToArr aVec
      fun loop i =
        if i >= n then ()
        else
          (RealArray.update (arr, i * n + i, RealArray.sub (arr, i * n + i) + delta);
           loop (i + 1))
    in
      loop 0;
      RealArray.vector arr
    end

  (* Clamp real value to [lo, hi]. *)
  fun clamp (lo : real, hi : real, x : real) : real =
    if x < lo then lo else if x > hi then hi else x

  (* Indexed iteration over a list. *)
  fun listAppi (f : int * 'a -> unit) (xs : 'a list) : unit =
    let
      fun go (_, []) = ()
        | go (i, y :: ys) = (f (i, y); go (i + 1, ys))
    in
      go (0, xs)
    end
end
