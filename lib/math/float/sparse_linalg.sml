(* Sparse CSR matrices, preconditioned Conjugate Gradient, RCM-ordered sparse
   LDL^T direct solver, Thick-Restart Lanczos symmetric eigensolver, and
   power iteration.

   Implements: SPARSE_LIN_ALG *)
structure SparseLinAlg :> SPARSE_LIN_ALG =
struct
  type csr_mat = {
    nrows : int,
    ncols : int,
    rowPtr : int vector,
    colIdx : int vector,
    values : RealVector.vector
  }

  type spd_factor = {
    n : int,
    perm : int vector,
    invPerm : int vector,
    lp : int vector,
    li : int vector,
    lx : RealVector.vector,
    dVec : RealVector.vector
  }

  datatype precond =
      PrecondNone
    | PrecondJacobi
    | PrecondSsor of real
    | PrecondIc0

  type cg_options = {
    tol : real,
    maxIter : int,
    precond : precond
  }

  type cg_result = {
    solution : real vector,
    residualNorm : real,
    iterations : int,
    converged : bool
  }

  type eigen_options = {
    k : int,
    tol : real,
    maxIter : int,
    seed : Word64.word
  }

  type eigen_result = {
    values : real vector,
    vectors : real vector vector,
    converged : bool
  }

  (* ---- Deterministic SplitMix64 PRNG (no extra library dependency) ---- *)

  val smGolden : Word64.word = 0wx9E3779B97F4A7C15

  fun smHash (z : Word64.word) : Word64.word =
    let
      val z = Word64.* (Word64.xorb (z, Word64.>> (z, 0w30)), 0wxBF58476D1CE4E5B9)
      val z = Word64.* (Word64.xorb (z, Word64.>> (z, 0w27)), 0wx94D049BB133111EB)
    in
      Word64.xorb (z, Word64.>> (z, 0w31))
    end

  fun smNextReal (st : Word64.word) : real * Word64.word =
    let
      val st' = Word64.+ (st, smGolden)
      val x = smHash st'
      val hi = Word64.toInt (Word64.>> (x, 0w37))
      val lo = Word64.toInt (Word64.andb (Word64.>> (x, 0w11), 0wx3FFFFFF))
      val u = (Real.fromInt hi * 67108864.0 + Real.fromInt lo) / 9007199254740992.0
    in
      (2.0 * u - 1.0, st')
    end

  (* ---- Small vector/array helpers ---- *)

  fun checkFiniteVec (v : real vector) : unit =
    Vector.app (fn x => if Real.isFinite x then () else raise Domain) v

  fun dotArr (a : real array, b : real array, n : int) : real =
    let
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + Array.sub (a, i) * Array.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun dotArrVec (a : real array, b : real vector, n : int) : real =
    let
      fun loop (i, acc) =
        if i >= n then acc
        else loop (i + 1, acc + Array.sub (a, i) * Vector.sub (b, i))
    in
      loop (0, 0.0)
    end

  fun norm2Arr (a : real array, n : int) : real =
    Math.sqrt (dotArr (a, a, n))

  fun norm2Vec (v : real vector) : real =
    let
      val n = Vector.length v
      fun loop (i, acc) =
        if i >= n then Math.sqrt acc
        else
          let val x = Vector.sub (v, i)
          in loop (i + 1, acc + x * x) end
    in
      loop (0, 0.0)
    end

  (* Binary search for column `target` in row `r` of canonical CSR matrix `a`. *)
  fun findInRow (a : csr_mat, r : int, target : int) : real option =
    let
      val rp = #rowPtr a
      val ci = #colIdx a
      val vs = #values a
      fun bsearch (lo, hi) =
        if lo > hi then NONE
        else
          let
            val mid = lo + (hi - lo) div 2
            val c = Vector.sub (ci, mid)
          in
            if c = target then SOME (RealVector.sub (vs, mid))
            else if c < target then bsearch (mid + 1, hi)
            else bsearch (lo, mid - 1)
          end
    in
      bsearch (Vector.sub (rp, r), Vector.sub (rp, r + 1) - 1)
    end

  (* ---- CSR Construction & Queries ---- *)

  fun fromTriplets {rows, cols, entries} : csr_mat =
    if rows < 0 orelse cols < 0 then
      raise LinAlg.DimensionMismatch "fromTriplets: negative matrix dimension"
    else
      let
        fun validate [] = ()
          | validate ((r, c, v) :: rest) =
              if r < 0 orelse r >= rows orelse c < 0 orelse c >= cols then
                raise LinAlg.DimensionMismatch "fromTriplets: index out of bounds"
              else if not (Real.isFinite v) then
                raise Domain
              else
                validate rest
        val () = validate entries
        fun cmp ((r1, c1, _), (r2, c2, _)) =
          case Int.compare (r1, r2) of
            EQUAL => Int.compare (c1, c2)
          | ord => ord
        val sorted = ListSort.sort cmp entries
        fun mergeDups ([], acc) = List.rev acc
          | mergeDups ((r, c, v) :: rest, []) = mergeDups (rest, [(r, c, v)])
          | mergeDups ((r, c, v) :: rest, (r0, c0, v0) :: acc) =
              if r = r0 andalso c = c0 then
                let val s = v0 + v
                in
                  if Real.isFinite s then mergeDups (rest, (r0, c0, s) :: acc)
                  else raise Domain
                end
              else
                mergeDups (rest, (r, c, v) :: (r0, c0, v0) :: acc)
        val merged = mergeDups (sorted, [])
        val nnzCount = List.length merged
        val rp = Array.array (rows + 1, 0)
        val ci = Array.array (nnzCount, 0)
        val vs = RealArray.array (nnzCount, 0.0)
        fun fill ([], _) = ()
          | fill ((r, c, v) :: rest, k) =
              (Array.update (rp, r + 1, Array.sub (rp, r + 1) + 1);
               Array.update (ci, k, c);
               RealArray.update (vs, k, v);
               fill (rest, k + 1))
        val () = fill (merged, 0)
        fun prefixSum i =
          if i > rows then ()
          else
            (Array.update (rp, i, Array.sub (rp, i - 1) + Array.sub (rp, i));
             prefixSum (i + 1))
        val () = if rows > 0 then prefixSum 1 else ()
      in
        {nrows = rows,
         ncols = cols,
         rowPtr = Array.vector rp,
         colIdx = Array.vector ci,
         values = RealArray.vector vs}
      end

  fun checkCsrMeta (whereName : string, rows : int, cols : int, rowPtr : int vector, colIdx : int vector, valLen : int) : int =
    if rows < 0 orelse cols < 0 then
      raise LinAlg.DimensionMismatch (whereName ^ ": negative matrix dimension")
    else if Vector.length rowPtr <> rows + 1 then
      raise LinAlg.DimensionMismatch (whereName ^ ": invalid rowPtr length")
    else if Vector.sub (rowPtr, 0) <> 0 then
      raise LinAlg.DimensionMismatch (whereName ^ ": rowPtr[0] must be 0")
    else
      let
        fun checkPtr i =
          if i >= rows then ()
          else
            let
              val a = Vector.sub (rowPtr, i)
              val b = Vector.sub (rowPtr, i + 1)
            in
              if a < 0 orelse b < a then
                raise LinAlg.DimensionMismatch (whereName ^ ": non-monotonic rowPtr")
              else
                checkPtr (i + 1)
            end
        val () = checkPtr 0
        val total = Vector.sub (rowPtr, rows)
      in
        if Vector.length colIdx <> total orelse valLen <> total then
          raise LinAlg.DimensionMismatch (whereName ^ ": colIdx/values length mismatch")
        else
          total
      end

  fun isCanonicalCsr (rows : int, rowPtr : int vector, colIdx : int vector) : bool =
    let
      fun chkRow r =
        if r >= rows then true
        else
          let
            val s = Vector.sub (rowPtr, r)
            val e = Vector.sub (rowPtr, r + 1)
            fun chk (k, prev) =
              if k >= e then true
              else
                let val c = Vector.sub (colIdx, k)
                in if c <= prev then false else chk (k + 1, c) end
          in
            chk (s, ~1) andalso chkRow (r + 1)
          end
    in
      chkRow 0
    end

  fun fromCsrReal {rows, cols, rowPtr, colIdx, values} : csr_mat =
    let
      val total = checkCsrMeta ("fromCsrReal", rows, cols, rowPtr, colIdx, RealVector.length values)
      fun checkEntries i =
        if i >= total then ()
        else
          let
            val c = Vector.sub (colIdx, i)
            val v = RealVector.sub (values, i)
          in
            if c < 0 orelse c >= cols then
              raise LinAlg.DimensionMismatch "fromCsrReal: column index out of bounds"
            else if not (Real.isFinite v) then
              raise Domain
            else
              checkEntries (i + 1)
          end
      val () = checkEntries 0
    in
      if isCanonicalCsr (rows, rowPtr, colIdx) then
        {nrows = rows, ncols = cols, rowPtr = rowPtr, colIdx = colIdx, values = values}
      else
        let
          fun collectRows (r, acc) =
            if r >= rows then List.rev acc
            else
              let
                val s = Vector.sub (rowPtr, r)
                val e = Vector.sub (rowPtr, r + 1)
                fun loop (k, a) =
                  if k >= e then a
                  else loop (k + 1, (r, Vector.sub (colIdx, k), RealVector.sub (values, k)) :: a)
              in
                collectRows (r + 1, loop (s, acc))
              end
        in
          fromTriplets {rows = rows, cols = cols, entries = collectRows (0, [])}
        end
    end

  fun fromCsr {rows, cols, rowPtr, colIdx, values} : csr_mat =
    let
      val total = checkCsrMeta ("fromCsr", rows, cols, rowPtr, colIdx, Vector.length values)
      fun checkEntries i =
        if i >= total then ()
        else
          let
            val c = Vector.sub (colIdx, i)
            val v = Vector.sub (values, i)
          in
            if c < 0 orelse c >= cols then
              raise LinAlg.DimensionMismatch "fromCsr: column index out of bounds"
            else if not (Real.isFinite v) then
              raise Domain
            else
              checkEntries (i + 1)
          end
      val () = checkEntries 0
    in
      if isCanonicalCsr (rows, rowPtr, colIdx) then
        {nrows = rows,
         ncols = cols,
         rowPtr = rowPtr,
         colIdx = colIdx,
         values = RealVector.tabulate (total, fn i => Vector.sub (values, i))}
      else
        let
          fun collectRows (r, acc) =
            if r >= rows then List.rev acc
            else
              let
                val s = Vector.sub (rowPtr, r)
                val e = Vector.sub (rowPtr, r + 1)
                fun loop (k, a) =
                  if k >= e then a
                  else loop (k + 1, (r, Vector.sub (colIdx, k), Vector.sub (values, k)) :: a)
              in
                collectRows (r + 1, loop (s, acc))
              end
        in
          fromTriplets {rows = rows, cols = cols, entries = collectRows (0, [])}
        end
    end

  fun rows (a : csr_mat) = #nrows a
  fun cols (a : csr_mat) = #ncols a
  fun nnz (a : csr_mat) = RealVector.length (#values a)
  fun rowPtr (a : csr_mat) = #rowPtr a
  fun colIdx (a : csr_mat) = #colIdx a
  fun valuesReal (a : csr_mat) = #values a

  fun rowEntries (a : csr_mat, r : int) : (int * real) list =
    if r < 0 orelse r >= #nrows a then
      raise Subscript
    else
      let
        val rp = #rowPtr a
        val ci = #colIdx a
        val vs = #values a
        val s = Vector.sub (rp, r)
        val e = Vector.sub (rp, r + 1)
        fun loop (k, acc) =
          if k < s then acc
          else loop (k - 1, (Vector.sub (ci, k), RealVector.sub (vs, k)) :: acc)
      in
        loop (e - 1, [])
      end

  fun sliceRows (a : csr_mat, idxs : int vector) : csr_mat =
    let
      val nr = #nrows a
      val nc = #ncols a
      val rp = #rowPtr a
      val ci = #colIdx a
      val vs = #values a
      val m = Vector.length idxs
      val outRp = Array.array (m + 1, 0)
      fun countLoop i =
        if i >= m then ()
        else
          let val r = Vector.sub (idxs, i)
          in
            if r < 0 orelse r >= nr then raise Subscript
            else
              let val rowLen = Vector.sub (rp, r + 1) - Vector.sub (rp, r)
              in
                Array.update (outRp, i + 1, Array.sub (outRp, i) + rowLen);
                countLoop (i + 1)
              end
          end
      val () = countLoop 0
      val total = Array.sub (outRp, m)
      val outCi = Array.array (total, 0)
      val outVs = RealArray.array (total, 0.0)
      fun fillLoop (i, dst) =
        if i >= m then ()
        else
          let
            val r = Vector.sub (idxs, i)
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun copyRow (k, d) =
              if k >= e then d
              else
                (Array.update (outCi, d, Vector.sub (ci, k));
                 RealArray.update (outVs, d, RealVector.sub (vs, k));
                 copyRow (k + 1, d + 1))
          in
            fillLoop (i + 1, copyRow (s, dst))
          end
      val () = fillLoop (0, 0)
    in
      {nrows = m,
       ncols = nc,
       rowPtr = Array.vector outRp,
       colIdx = Array.vector outCi,
       values = RealArray.vector outVs}
    end

  fun checkFiniteRealVec (rv : RealVector.vector) : unit =
    if RealVector.all Real.isFinite rv then ()
    else raise Domain

  fun scaleRows (a : csr_mat, w : Tensor.f64) : csr_mat =
    if Tensor.rank w <> 1 orelse Tensor.dim (w, 0) <> #nrows a then
      raise LinAlg.DimensionMismatch "scaleRows: expected 1-D tensor of length rows a"
    else
      let
        val wv = Tensor.toRealVector w
        val () = checkFiniteRealVec wv
        val nr = #nrows a
        val rp = #rowPtr a
        val vs = #values a
        val total = RealVector.length vs
        val outVs = RealArray.array (total, 0.0)
        fun rowLoop r =
          if r >= nr then ()
          else
            let
              val wr = RealVector.sub (wv, r)
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun colLoop k =
                if k >= e then ()
                else
                  let val v = RealVector.sub (vs, k) * wr
                  in
                    if Real.isFinite v then
                      (RealArray.update (outVs, k, v); colLoop (k + 1))
                    else raise Domain
                  end
            in
              colLoop s;
              rowLoop (r + 1)
            end
        val () = rowLoop 0
      in
        {nrows = #nrows a,
         ncols = #ncols a,
         rowPtr = #rowPtr a,
         colIdx = #colIdx a,
         values = RealArray.vector outVs}
      end

  fun scaleCols (a : csr_mat, w : Tensor.f64) : csr_mat =
    if Tensor.rank w <> 1 orelse Tensor.dim (w, 0) <> #ncols a then
      raise LinAlg.DimensionMismatch "scaleCols: expected 1-D tensor of length cols a"
    else
      let
        val wv = Tensor.toRealVector w
        val () = checkFiniteRealVec wv
        val ci = #colIdx a
        val vs = #values a
        val total = RealVector.length vs
        val outVs = RealArray.array (total, 0.0)
        fun loop k =
          if k >= total then ()
          else
            let
              val c = Vector.sub (ci, k)
              val v = RealVector.sub (vs, k) * RealVector.sub (wv, c)
            in
              if Real.isFinite v then
                (RealArray.update (outVs, k, v); loop (k + 1))
              else raise Domain
            end
        val () = loop 0
      in
        {nrows = #nrows a,
         ncols = #ncols a,
         rowPtr = #rowPtr a,
         colIdx = #colIdx a,
         values = RealArray.vector outVs}
      end

  fun colNormsSq (a : csr_mat) : Tensor.f64 =
    let
      val nc = #ncols a
      val ci = #colIdx a
      val vs = #values a
      val total = RealVector.length vs
      val acc = RealArray.array (nc, 0.0)
      fun loop k =
        if k >= total then ()
        else
          let
            val c = Vector.sub (ci, k)
            val v = RealVector.sub (vs, k)
          in
            RealArray.update (acc, c, RealArray.sub (acc, c) + v * v);
            loop (k + 1)
          end
      val () = loop 0
    in
      Tensor.fromRealVector ([nc], RealArray.vector acc)
    end

  fun transpose (a : csr_mat) : csr_mat =
    let
      val nr = #nrows a
      val nc = #ncols a
      val rp = #rowPtr a
      val ci = #colIdx a
      val vs = #values a
      val total = RealVector.length vs
      val counts = Array.array (nc, 0)
      fun countLoop k =
        if k >= total then ()
        else
          let val c = Vector.sub (ci, k)
          in Array.update (counts, c, Array.sub (counts, c) + 1); countLoop (k + 1) end
      val () = countLoop 0
      val outRp = Array.array (nc + 1, 0)
      fun prefix i =
        if i >= nc then ()
        else
          (Array.update (outRp, i + 1, Array.sub (outRp, i) + Array.sub (counts, i));
           prefix (i + 1))
      val () = prefix 0
      val next = Array.tabulate (nc, fn i => Array.sub (outRp, i))
      val outCi = Array.array (total, 0)
      val outVs = RealArray.array (total, 0.0)
      fun fillRow r =
        if r >= nr then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun step k =
              if k >= e then ()
              else
                let
                  val c = Vector.sub (ci, k)
                  val pos = Array.sub (next, c)
                in
                  Array.update (next, c, pos + 1);
                  Array.update (outCi, pos, r);
                  RealArray.update (outVs, pos, RealVector.sub (vs, k));
                  step (k + 1)
                end
          in
            step s;
            fillRow (r + 1)
          end
      val () = fillRow 0
    in
      {nrows = nc,
       ncols = nr,
       rowPtr = Array.vector outRp,
       colIdx = Array.vector outCi,
       values = RealArray.vector outVs}
    end

  fun matVecInto (a : csr_mat, x : real array, y : real array) : unit =
    let
      val nr = #nrows a
      val rp = #rowPtr a
      val ci = #colIdx a
      val vs = #values a
      fun rowLoop r =
        if r >= nr then ()
        else
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun colLoop (k, acc) =
              if k >= e then acc
              else colLoop (k + 1, acc + RealVector.sub (vs, k) * Array.sub (x, Vector.sub (ci, k)))
          in
            Array.update (y, r, colLoop (s, 0.0));
            rowLoop (r + 1)
          end
    in
      rowLoop 0
    end

  fun matVec (a : csr_mat, x : real vector) : real vector =
    if Vector.length x <> #ncols a then
      raise LinAlg.DimensionMismatch "matVec: incompatible dimensions"
    else
      let
        val nr = #nrows a
        val rp = #rowPtr a
        val ci = #colIdx a
        val vs = #values a
      in
        Vector.tabulate (nr, fn r =>
          let
            val s = Vector.sub (rp, r)
            val e = Vector.sub (rp, r + 1)
            fun colLoop (k, acc) =
              if k >= e then acc
              else colLoop (k + 1, acc + RealVector.sub (vs, k) * Vector.sub (x, Vector.sub (ci, k)))
          in
            colLoop (s, 0.0)
          end)
      end

  fun matVecT (a : csr_mat, y : real vector) : real vector =
    if Vector.length y <> #nrows a then
      raise LinAlg.DimensionMismatch "matVecT: incompatible dimensions"
    else
      let
        val nr = #nrows a
        val nc = #ncols a
        val rp = #rowPtr a
        val ci = #colIdx a
        val vs = #values a
        val out = RealArray.array (nc, 0.0)
        fun rowLoop r =
          if r >= nr then ()
          else
            let
              val yr = Vector.sub (y, r)
              val s = Vector.sub (rp, r)
              val e = Vector.sub (rp, r + 1)
              fun colLoop k =
                if k >= e then ()
                else
                  let val c = Vector.sub (ci, k)
                  in
                    RealArray.update (out, c, RealArray.sub (out, c) + RealVector.sub (vs, k) * yr);
                    colLoop (k + 1)
                  end
            in
              colLoop s;
              rowLoop (r + 1)
            end
        val () = rowLoop 0
      in
        Vector.tabulate (nc, fn i => RealArray.sub (out, i))
      end

  fun matMulDense (a : csr_mat, x : Tensor.f64) : Tensor.f64 =
    if Tensor.rank x <> 2 orelse Tensor.dim (x, 0) <> #ncols a then
      raise LinAlg.DimensionMismatch "matMulDense: expected rank-2 tensor with cols a rows"
    else
      let
        val nr = #nrows a
        val kCols = Tensor.dim (x, 1)
        val xv = Tensor.toRealVector x
        val () = checkFiniteRealVec xv
      in
        if nr = 0 orelse kCols = 0 then
          Tensor.zeros TensorDtype.f64 [nr, kCols]
          handle TensorError.TensorError {message, ...} => raise LinAlg.DimensionMismatch message
        else
          let
            val rp = #rowPtr a
            val ci = #colIdx a
            val vs = #values a
            val out = RealArray.array (nr * kCols, 0.0)
            fun rowLoop r =
              if r >= nr then ()
              else
                let
                  val s = Vector.sub (rp, r)
                  val e = Vector.sub (rp, r + 1)
                  val outOff = r * kCols
                  fun nnzLoop p =
                    if p >= e then ()
                    else
                      let
                        val v = RealVector.sub (vs, p)
                        val xOff = Vector.sub (ci, p) * kCols
                        fun jLoop j =
                          if j >= kCols then ()
                          else
                            (RealArray.update (out, outOff + j,
                               RealArray.sub (out, outOff + j) + v * RealVector.sub (xv, xOff + j));
                             jLoop (j + 1))
                      in
                        jLoop 0;
                        nnzLoop (p + 1)
                      end
                in
                  nnzLoop s;
                  rowLoop (r + 1)
                end
            val () = rowLoop 0
          in
            Tensor.fromRealVector ([nr, kCols], RealArray.vector out)
            handle TensorError.TensorError {message, ...} => raise LinAlg.DimensionMismatch message
          end
      end

  fun matMulDenseT (a : csr_mat, x : Tensor.f64) : Tensor.f64 =
    if Tensor.rank x <> 2 orelse Tensor.dim (x, 0) <> #nrows a then
      raise LinAlg.DimensionMismatch "matMulDenseT: expected rank-2 tensor with rows a rows"
    else
      let
        val nr = #nrows a
        val nc = #ncols a
        val kCols = Tensor.dim (x, 1)
        val xv = Tensor.toRealVector x
        val () = checkFiniteRealVec xv
      in
        if nc = 0 orelse kCols = 0 then
          Tensor.zeros TensorDtype.f64 [nc, kCols]
          handle TensorError.TensorError {message, ...} => raise LinAlg.DimensionMismatch message
        else
          let
            val rp = #rowPtr a
            val ci = #colIdx a
            val vs = #values a
            val out = RealArray.array (nc * kCols, 0.0)
            fun rowLoop r =
              if r >= nr then ()
              else
                let
                  val s = Vector.sub (rp, r)
                  val e = Vector.sub (rp, r + 1)
                  val xOff = r * kCols
                  fun nnzLoop p =
                    if p >= e then ()
                    else
                      let
                        val v = RealVector.sub (vs, p)
                        val outOff = Vector.sub (ci, p) * kCols
                        fun jLoop j =
                          if j >= kCols then ()
                          else
                            (RealArray.update (out, outOff + j,
                               RealArray.sub (out, outOff + j) + v * RealVector.sub (xv, xOff + j));
                             jLoop (j + 1))
                      in
                        jLoop 0;
                        nnzLoop (p + 1)
                      end
                in
                  nnzLoop s;
                  rowLoop (r + 1)
                end
            val () = rowLoop 0
          in
            Tensor.fromRealVector ([nc, kCols], RealArray.vector out)
            handle TensorError.TensorError {message, ...} => raise LinAlg.DimensionMismatch message
          end
      end

  fun toTensor (a : csr_mat) : Tensor.f64 =
    let
      val nr = #nrows a
      val nc = #ncols a
    in
      if nr = 0 orelse nc = 0 then
        Tensor.zeros TensorDtype.f64 [nr, nc]
        handle TensorError.TensorError {message, ...} => raise LinAlg.DimensionMismatch message
      else
        let
          val rp = #rowPtr a
          val ci = #colIdx a
          val vs = #values a
          val out = RealArray.array (nr * nc, 0.0)
          fun rowLoop r =
            if r >= nr then ()
            else
              let
                val s = Vector.sub (rp, r)
                val e = Vector.sub (rp, r + 1)
                val rowOff = r * nc
                fun colLoop p =
                  if p >= e then ()
                  else
                    (RealArray.update (out, rowOff + Vector.sub (ci, p), RealVector.sub (vs, p));
                     colLoop (p + 1))
              in
                colLoop s;
                rowLoop (r + 1)
              end
          val () = rowLoop 0
        in
          Tensor.fromRealVector ([nr, nc], RealArray.vector out)
          handle TensorError.TensorError {message, ...} => raise LinAlg.DimensionMismatch message
        end
    end

  fun fromTensor {tol : real} (t : Tensor.f64) : csr_mat =
    if not (Real.isFinite tol) orelse tol < 0.0 then
      raise Domain
    else if Tensor.rank t <> 2 then
      raise LinAlg.DimensionMismatch "fromTensor: expected rank-2 tensor"
    else
      let
        val nr = Tensor.dim (t, 0)
        val nc = Tensor.dim (t, 1)
        val tv = Tensor.toRealVector t
        val total = nr * nc
        fun countNnz (i, acc) =
          if i >= total then acc
          else
            let val v = RealVector.sub (tv, i)
            in
              if not (Real.isFinite v) then raise Domain
              else if Real.abs v > tol then countNnz (i + 1, acc + 1)
              else countNnz (i + 1, acc)
            end
        val nnzCount = countNnz (0, 0)
        val rp = Array.array (nr + 1, 0)
        val ci = Array.array (nnzCount, 0)
        val vs = RealArray.array (nnzCount, 0.0)
        fun fillRow (r, dst) =
          if r >= nr then ()
          else
            let
              val rowOff = r * nc
              fun fillCol (c, d) =
                if c >= nc then d
                else
                  let val v = RealVector.sub (tv, rowOff + c)
                  in
                    if Real.abs v > tol then
                      (Array.update (ci, d, c);
                       RealArray.update (vs, d, v);
                       fillCol (c + 1, d + 1))
                    else
                      fillCol (c + 1, d)
                  end
              val dstNext = fillCol (0, dst)
            in
              Array.update (rp, r + 1, dstNext);
              fillRow (r + 1, dstNext)
            end
        val () = fillRow (0, 0)
      in
        {nrows = nr,
         ncols = nc,
         rowPtr = Array.vector rp,
         colIdx = Array.vector ci,
         values = RealArray.vector vs}
      end

  fun diag (a : csr_mat) : real vector =
    let
      val n = Int.min (#nrows a, #ncols a)
    in
      Vector.tabulate (n, fn i =>
        case findInRow (a, i, i) of
          SOME v => v
        | NONE => 0.0)
    end

  (* ---- Symmetry validation ---- *)

  fun requireSquareSym (name : string, a : csr_mat) : int =
    if #nrows a <> #ncols a then
      raise LinAlg.DimensionMismatch (name ^ ": matrix must be square")
    else
      let
        val n = #nrows a
        val rp = #rowPtr a
        val ci = #colIdx a
        val vs = #values a
        fun checkRow i =
          if i >= n then ()
          else
            let
              val s = Vector.sub (rp, i)
              val e = Vector.sub (rp, i + 1)
              fun checkCol k =
                if k >= e then ()
                else
                  let
                    val j = Vector.sub (ci, k)
                    val v = RealVector.sub (vs, k)
                  in
                    if i = j then checkCol (k + 1)
                    else
                      let
                        val symOk =
                          case findInRow (a, j, i) of
                            SOME w =>
                              let val scale = Real.max (1.0, Real.max (Real.abs v, Real.abs w))
                              in Real.abs (v - w) <= 1.0e~12 * scale end
                          | NONE => Real.abs v <= 1.0e~12
                      in
                        if symOk then checkCol (k + 1)
                        else raise LinAlg.SingularMatrix (name ^ ": matrix is not symmetric")
                      end
                  end
            in
              checkCol s;
              checkRow (i + 1)
            end
      in
        checkRow 0;
        n
      end

  (* ---- Reverse Cuthill-McKee Ordering ---- *)

  fun buildUndirectedAdj (a : csr_mat, n : int) : int list vector =
    let
      val rp = #rowPtr a
      val ci = #colIdx a
      val raw = Array.array (n, [] : int list)
      fun addEdges i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            fun loop k =
              if k >= e then ()
              else
                let val j = Vector.sub (ci, k)
                in
                  if i <> j then
                    (Array.update (raw, i, j :: Array.sub (raw, i));
                     Array.update (raw, j, i :: Array.sub (raw, j)))
                  else ();
                  loop (k + 1)
                end
          in
            loop s;
            addEdges (i + 1)
          end
      val () = addEdges 0
    in
      Vector.tabulate (n, fn i => ListSort.sortUnique Int.compare (Array.sub (raw, i)))
    end

  fun rcmOrder (a : csr_mat) : int vector =
    if #nrows a <> #ncols a then
      raise LinAlg.DimensionMismatch "rcmOrder: matrix must be square"
    else if #nrows a = 0 then
      Vector.fromList []
    else
      let
        val n = #nrows a
        val adj = buildUndirectedAdj (a, n)
        val deg = Vector.map List.length adj
        val visited = Array.array (n, false)
        val seenMark = Array.array (n, 0)
        val markGen = ref 0
        val qArr = Array.array (n, 0)
        val resultRev = ref ([] : int list)

        (* Find pseudo-peripheral starting vertex in seed's component via George-Liu. *)
        fun findStart seed =
          let
            fun bfsLevel root =
              let
                val gen = !markGen + 1
                val () = markGen := gen
                val head = ref 0
                val tail = ref 1
                val () = Array.update (seenMark, root, gen)
                val () = Array.update (qArr, 0, root)
                val levelStart = ref 0
                val depth = ref 0
                fun loop () =
                  if !head >= !tail then ()
                  else
                    let
                      val levelEnd = !tail
                    in
                      levelStart := !head;
                      depth := !depth + 1;
                      while !head < levelEnd do (
                        let
                          val u = Array.sub (qArr, !head)
                          val () = head := !head + 1
                        in
                          List.app (fn v =>
                            if Array.sub (seenMark, v) <> gen then
                              (Array.update (seenMark, v, gen);
                               Array.update (qArr, !tail, v);
                               tail := !tail + 1)
                            else ()) (Vector.sub (adj, u))
                        end
                      );
                      loop ()
                    end
                val () = loop ()
                val best = ref (Array.sub (qArr, !levelStart))
                val bestDeg = ref (Vector.sub (deg, !best))
                fun pick i =
                  if i >= !tail then ()
                  else
                    let
                      val v = Array.sub (qArr, i)
                      val dv = Vector.sub (deg, v)
                    in
                      if dv < !bestDeg orelse (dv = !bestDeg andalso v < !best) then
                        (best := v; bestDeg := dv)
                      else ();
                      pick (i + 1)
                    end
                val () = pick (!levelStart + 1)
              in
                (!depth, !best)
              end

            fun iterate (u, prevDepth, iters) =
              if iters >= 10 then u
              else
                let val (d, nextU) = bfsLevel u
                in
                  if d > prevDepth then iterate (nextU, d, iters + 1)
                  else u
                end
          in
            iterate (seed, 0, 0)
          end

        fun cmpDeg (u, v) =
          case Int.compare (Vector.sub (deg, u), Vector.sub (deg, v)) of
            EQUAL => Int.compare (u, v)
          | ord => ord

        fun runComponent seed =
          let
            val start = findStart seed
            val head = ref 0
            val tail = ref 1
            val compOrder = ref [start]
            val () = Array.update (visited, start, true)
            val () = Array.update (qArr, 0, start)
          in
            while !head < !tail do (
              let
                val u = Array.sub (qArr, !head)
                val () = head := !head + 1
                val unvis =
                  List.filter (fn v => not (Array.sub (visited, v))) (Vector.sub (adj, u))
                val sorted = ListSort.sort cmpDeg unvis
              in
                List.app (fn v =>
                  (Array.update (visited, v, true);
                   Array.update (qArr, !tail, v);
                   tail := !tail + 1;
                   compOrder := v :: !compOrder)) sorted
              end
            );
            (* compOrder is already reversed CM (RCM) for this component! *)
            List.app (fn v => resultRev := v :: !resultRev) (!compOrder)
          end

        fun scan i =
          if i >= n then ()
          else
            (if not (Array.sub (visited, i)) then runComponent i else ();
             scan (i + 1))
      in
        scan 0;
        Vector.fromList (List.rev (!resultRev))
      end

  (* ---- Preconditioners & Conjugate Gradient (solveCg) ---- *)

  fun buildJacobi (a : csr_mat, n : int) : real array -> real array -> unit =
    let
      val invD = Array.tabulate (n, fn i =>
        case findInRow (a, i, i) of
          SOME d => if Real.abs d <= 1.0e~300 then 1.0 else 1.0 / d
        | NONE => 1.0)
    in
      fn r => fn z =>
        let
          fun loop i =
            if i >= n then ()
            else (Array.update (z, i, Array.sub (r, i) * Array.sub (invD, i)); loop (i + 1))
        in
          loop 0
        end
    end

  fun buildSsor (a : csr_mat, n : int, omega : real) : real array -> real array -> unit =
    let
      val rp = #rowPtr a
      val ci = #colIdx a
      val vs = #values a
      val dArr = Array.tabulate (n, fn i =>
        case findInRow (a, i, i) of
          SOME d => if Real.abs d <= 1.0e~300 then 1.0 else d
        | NONE => 1.0)
      val tmp = Array.array (n, 0.0)
    in
      fn r => fn z =>
        let
          (* Forward sweep: (D + omega * L) * tmp = r *)
          fun fwd i =
            if i >= n then ()
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                fun sumL (k, acc) =
                  if k >= e then acc
                  else
                    let val j = Vector.sub (ci, k)
                    in
                      if j < i then sumL (k + 1, acc + RealVector.sub (vs, k) * Array.sub (tmp, j))
                      else acc
                    end
                val rhs = Array.sub (r, i) - omega * sumL (s, 0.0)
              in
                Array.update (tmp, i, rhs / Array.sub (dArr, i));
                fwd (i + 1)
              end
          val () = fwd 0

          (* Backward sweep: (D + omega * U) * z = D * tmp *)
          fun bwd i =
            if i < 0 then ()
            else
              let
                val s = Vector.sub (rp, i)
                val e = Vector.sub (rp, i + 1)
                fun sumU (k, acc) =
                  if k >= e then acc
                  else
                    let val j = Vector.sub (ci, k)
                    in
                      if j > i then sumU (k + 1, acc + RealVector.sub (vs, k) * Array.sub (z, j))
                      else sumU (k + 1, acc)
                    end
                val di = Array.sub (dArr, i)
                val rhs = di * Array.sub (tmp, i) - omega * sumU (s, 0.0)
              in
                Array.update (z, i, rhs / di);
                bwd (i - 1)
              end
        in
          bwd (n - 1)
        end
    end

  fun buildIc0 (a : csr_mat, n : int) : real array -> real array -> unit =
    let
      (* Build lower-triangular CSR pattern L (including diagonal slot for every row). *)
      val rp = #rowPtr a
      val ci = #colIdx a
      val vs = #values a

      val lRowPtr = Array.array (n + 1, 0)
      val colList = ref ([] : int list)
      val valList = ref ([] : real list)

      fun collectLower i =
        if i >= n then ()
        else
          let
            val s = Vector.sub (rp, i)
            val e = Vector.sub (rp, i + 1)
            val sawDiag = ref false
            val cnt = ref 0
            fun loop k =
              if k >= e then ()
              else
                let val j = Vector.sub (ci, k)
                in
                  if j <= i then
                    (if j = i then sawDiag := true else ();
                     colList := j :: !colList;
                     valList := RealVector.sub (vs, k) :: !valList;
                     cnt := !cnt + 1;
                     loop (k + 1))
                  else ()
                end
            val () = loop s
            val () =
              if not (!sawDiag) then
                (colList := i :: !colList;
                 valList := 0.0 :: !valList;
                 cnt := !cnt + 1)
              else ()
          in
            Array.update (lRowPtr, i + 1, Array.sub (lRowPtr, i) + !cnt);
            collectLower (i + 1)
          end
      val () = collectLower 0

      val lCol = Array.fromList (List.rev (!colList))
      val lVal = Array.fromList (List.rev (!valList))
      val diagIdx = Array.tabulate (n, fn i => Array.sub (lRowPtr, i + 1) - 1)
      val failed = ref false

      (* Compute IC(0) entries row by row *)
      fun factorRow i =
        if i >= n orelse !failed then ()
        else
          let
            val si = Array.sub (lRowPtr, i)
            val di = Array.sub (diagIdx, i)
            val aii = Array.sub (lVal, di)
            val offSumSq = ref 0.0

            fun innerSum (p1, e1, p2, e2, acc) =
              if p1 >= e1 orelse p2 >= e2 then acc
              else
                let
                  val c1 = Array.sub (lCol, p1)
                  val c2 = Array.sub (lCol, p2)
                in
                  if c1 = c2 then
                    innerSum (p1 + 1, e1, p2 + 1, e2, acc + Array.sub (lVal, p1) * Array.sub (lVal, p2))
                  else if c1 < c2 then
                    innerSum (p1 + 1, e1, p2, e2, acc)
                  else
                    innerSum (p1, e1, p2 + 1, e2, acc)
                end

            fun colStep p =
              if p >= di then ()
              else
                let
                  val j = Array.sub (lCol, p)
                  val sj = Array.sub (lRowPtr, j)
                  val dj = Array.sub (diagIdx, j)
                  val dot = innerSum (si, p, sj, dj, 0.0)
                  val lij = (Array.sub (lVal, p) - dot) / Array.sub (lVal, dj)
                in
                  Array.update (lVal, p, lij);
                  offSumSq := !offSumSq + lij * lij;
                  colStep (p + 1)
                end
            val () = colStep si
            val d = aii - !offSumSq
          in
            if si = di andalso Real.abs aii <= 1.0e~300 then
              (* Isolated row with zero diagonal: safe unit pivot *)
              (Array.update (lVal, di, 1.0); factorRow (i + 1))
            else if not (Real.isFinite d) orelse d <= 1.0e~15 * Real.max (1.0, Real.abs aii) then
              failed := true
            else
              (Array.update (lVal, di, Math.sqrt d);
               factorRow (i + 1))
          end
      val () = factorRow 0
    in
      if !failed then
        buildJacobi (a, n)
      else
        let
          val y = Array.array (n, 0.0)
        in
          fn r => fn z =>
            let
              fun fwd i =
                if i >= n then ()
                else
                  let
                    val si = Array.sub (lRowPtr, i)
                    val di = Array.sub (diagIdx, i)
                    fun sumL (p, acc) =
                      if p >= di then acc
                      else sumL (p + 1, acc + Array.sub (lVal, p) * Array.sub (y, Array.sub (lCol, p)))
                    val s = sumL (si, 0.0)
                  in
                    Array.update (y, i, (Array.sub (r, i) - s) / Array.sub (lVal, di));
                    fwd (i + 1)
                  end
              val () = fwd 0

              fun copyY i =
                if i >= n then ()
                else (Array.update (z, i, Array.sub (y, i)); copyY (i + 1))
              val () = copyY 0

              fun bwd i =
                if i < 0 then ()
                else
                  let
                    val si = Array.sub (lRowPtr, i)
                    val di = Array.sub (diagIdx, i)
                    val zi = Array.sub (z, i) / Array.sub (lVal, di)
                    fun subCol p =
                      if p >= di then ()
                      else
                        let val j = Array.sub (lCol, p)
                        in
                          Array.update (z, j, Array.sub (z, j) - Array.sub (lVal, p) * zi);
                          subCol (p + 1)
                        end
                  in
                    Array.update (z, i, zi);
                    subCol si;
                    bwd (i - 1)
                  end
            in
              bwd (n - 1)
            end
        end
    end

  fun solveCg {tol, maxIter, precond} (a : csr_mat, b : real vector, x0Opt : real vector option) : cg_result =
    if not (Real.isFinite tol) orelse tol <= 0.0 orelse maxIter < 0 then
      raise Domain
    else
      let
        val n = requireSquareSym ("solveCg", a)
        val () =
          if Vector.length b <> n then
            raise LinAlg.DimensionMismatch "solveCg: rhs length mismatch"
          else ()
        val () = checkFiniteVec b
        val () =
          case x0Opt of
            SOME x0 =>
              if Vector.length x0 <> n then
                raise LinAlg.DimensionMismatch "solveCg: initial guess length mismatch"
              else checkFiniteVec x0
          | NONE => ()
        val () =
          case precond of
            PrecondSsor omega =>
              if not (Real.isFinite omega) orelse omega <= 0.0 orelse omega >= 2.0 then
                raise Domain
              else ()
          | _ => ()
      in
        if n = 0 then
          {solution = Vector.fromList [], residualNorm = 0.0, iterations = 0, converged = true}
        else
          let
            val applyPre =
              case precond of
                PrecondNone =>
                  (fn r => fn z =>
                     let fun cp i = if i >= n then () else (Array.update (z, i, Array.sub (r, i)); cp (i + 1))
                     in cp 0 end)
              | PrecondJacobi => buildJacobi (a, n)
              | PrecondSsor omega => buildSsor (a, n, omega)
              | PrecondIc0 => buildIc0 (a, n)

            val x =
              case x0Opt of
                SOME x0 => Array.tabulate (n, fn i => Vector.sub (x0, i))
              | NONE => Array.array (n, 0.0)
            val r = Array.array (n, 0.0)
            val z = Array.array (n, 0.0)
            val p = Array.array (n, 0.0)
            val ap = Array.array (n, 0.0)

            fun computeTrueResidual () =
              let
                val () = matVecInto (a, x, ap)
                fun loop i =
                  if i >= n then ()
                  else (Array.update (r, i, Vector.sub (b, i) - Array.sub (ap, i)); loop (i + 1))
              in
                loop 0;
                norm2Arr (r, n)
              end

            val bNorm = norm2Vec b
            val thresh = if bNorm > 0.0 then tol * bNorm else tol
            val rNorm0 = computeTrueResidual ()
          in
            if rNorm0 <= thresh then
              {solution = Array.vector x, residualNorm = rNorm0, iterations = 0, converged = true}
            else if maxIter = 0 then
              {solution = Array.vector x, residualNorm = rNorm0, iterations = 0, converged = false}
            else
              let
                val () = applyPre r z
                val () =
                  let fun cp i = if i >= n then () else (Array.update (p, i, Array.sub (z, i)); cp (i + 1))
                  in cp 0 end
                val rz = ref (dotArr (r, z, n))

                fun loop (iter, finalRNorm) =
                  if iter >= maxIter then
                    let val rn = computeTrueResidual ()
                    in (rn, iter, rn <= thresh) end
                  else if not (Real.isFinite (!rz)) orelse !rz <= 0.0 then
                    let val rn = computeTrueResidual ()
                    in (rn, iter, rn <= thresh) end
                  else
                    let
                      val () = matVecInto (a, p, ap)
                      val pAp = dotArr (p, ap, n)
                    in
                      if not (Real.isFinite pAp) orelse pAp <= 0.0 then
                        let val rn = computeTrueResidual ()
                        in (rn, iter, rn <= thresh) end
                      else
                        let
                          val alpha = !rz / pAp
                          fun updateXR i =
                            if i >= n then ()
                            else
                              (Array.update (x, i, Array.sub (x, i) + alpha * Array.sub (p, i));
                               Array.update (r, i, Array.sub (r, i) - alpha * Array.sub (ap, i));
                               updateXR (i + 1))
                          val () = updateXR 0
                          val iter1 = iter + 1
                          val rNormEst =
                            if iter1 mod 50 = 0 then computeTrueResidual ()
                            else norm2Arr (r, n)
                        in
                          if rNormEst <= thresh then
                            let val trueR = computeTrueResidual ()
                            in
                              if trueR <= thresh then (trueR, iter1, true)
                              else
                                let
                                  val () = applyPre r z
                                  val rzNew = dotArr (r, z, n)
                                  val beta = if !rz > 0.0 then rzNew / !rz else 0.0
                                  fun updateP i =
                                    if i >= n then ()
                                    else
                                      (Array.update (p, i, Array.sub (z, i) + beta * Array.sub (p, i));
                                       updateP (i + 1))
                                in
                                  rz := rzNew;
                                  updateP 0;
                                  loop (iter1, trueR)
                                end
                            end
                          else
                            let
                              val () = applyPre r z
                              val rzNew = dotArr (r, z, n)
                              val beta = rzNew / !rz
                              fun updateP i =
                                if i >= n then ()
                                else
                                  (Array.update (p, i, Array.sub (z, i) + beta * Array.sub (p, i));
                                   updateP (i + 1))
                            in
                              rz := rzNew;
                              updateP 0;
                              loop (iter1, rNormEst)
                            end
                        end
                    end

                val (resNorm, iters, conv) = loop (0, rNorm0)
              in
                {solution = Array.vector x,
                 residualNorm = resNorm,
                 iterations = iters,
                 converged = conv}
              end
          end
      end

  (* ---- Direct Sparse Symmetric Solver (RCM + Sparse LDL^T) ---- *)

  fun factorLdlt (whereName : string, a : csr_mat) : spd_factor =
    let
      val n = requireSquareSym (whereName, a)
    in
      if n = 0 then
        {n = 0,
         perm = Vector.fromList [],
         invPerm = Vector.fromList [],
         lp = Vector.fromList [0],
         li = Vector.fromList [],
         lx = RealVector.fromList [],
         dVec = RealVector.fromList []}
      else
        let
          val perm = rcmOrder a
          val invPermArr = Array.array (n, 0)
          val () =
            let fun fill i = if i >= n then () else (Array.update (invPermArr, Vector.sub (perm, i), i); fill (i + 1))
            in fill 0 end

          (* Build permuted upper-triangular CSC representation (col k has i < k)
             and permuted diagonal `diagA[k]`. *)
          val rp = #rowPtr a
          val ci = #colIdx a
          val vs = #values a

          val diagA = Array.array (n, 0.0)
          val upperColRaw = Array.array (n, [] : (int * real) list)
          fun buildPermuted iOld =
            if iOld >= n then ()
            else
              let
                val iNew = Array.sub (invPermArr, iOld)
                val s = Vector.sub (rp, iOld)
                val e = Vector.sub (rp, iOld + 1)
                fun step p =
                  if p >= e then ()
                  else
                    let
                      val jOld = Vector.sub (ci, p)
                      val jNew = Array.sub (invPermArr, jOld)
                      val v = RealVector.sub (vs, p)
                    in
                      if iNew = jNew then
                        Array.update (diagA, iNew, v)
                      else if iNew < jNew then
                        Array.update (upperColRaw, jNew, (iNew, v) :: Array.sub (upperColRaw, jNew))
                      else ();
                      step (p + 1)
                    end
              in
                step s;
                buildPermuted (iOld + 1)
              end
          val () = buildPermuted 0

          val maxAbsDiag =
            let
              fun loop (i, m) =
                if i >= n then m
                else loop (i + 1, Real.max (m, Real.abs (Array.sub (diagA, i))))
            in
              loop (0, 0.0)
            end
          val epsPivot = 1.0e~13 * Real.max (1.0e~300, maxAbsDiag)

          (* Symbolic LDL^T (Davis Algorithm 849) *)
          val parent = Array.array (n, ~1)
          val lnz = Array.array (n, 0)
          val flag = Array.array (n, ~1)

          fun symStep k =
            if k >= n then ()
            else
              let
                val () = Array.update (flag, k, k)
                fun walkUp i =
                  if i = ~1 orelse Array.sub (flag, i) = k then ()
                  else
                    (if Array.sub (parent, i) = ~1 then Array.update (parent, i, k) else ();
                     Array.update (lnz, i, Array.sub (lnz, i) + 1);
                     Array.update (flag, i, k);
                     walkUp (Array.sub (parent, i)))
              in
                List.app (fn (i, _) => walkUp i) (Array.sub (upperColRaw, k));
                symStep (k + 1)
              end
          val () = symStep 0

          val lp = Array.array (n + 1, 0)
          fun buildLp i =
            if i >= n then ()
            else (Array.update (lp, i + 1, Array.sub (lp, i) + Array.sub (lnz, i)); buildLp (i + 1))
          val () = buildLp 0

          val nnzL = Array.sub (lp, n)
          val li = Array.array (nnzL, 0)
          val lx = RealArray.array (nnzL, 0.0)
          val lNext = Array.tabulate (n, fn i => Array.sub (lp, i))
          val dVec = RealArray.array (n, 0.0)

          (* Numeric LDL^T *)
          val y = Array.array (n, 0.0)
          val pattern = Array.array (n, 0)
          val path = Array.array (n, 0)
          val () = Array.modify (fn _ => ~1) flag

          fun numStep k =
            if k >= n then ()
            else
              let
                val () = Array.update (flag, k, k)
                val top = ref n
                fun addReach (i, v) =
                  let
                    val () = Array.update (y, i, Array.sub (y, i) + v)
                    fun trace (c, len) =
                      if c = ~1 orelse Array.sub (flag, c) = k then len
                      else
                        (Array.update (path, len, c);
                         Array.update (flag, c, k);
                         trace (Array.sub (parent, c), len + 1))
                    val plen = trace (i, 0)
                    fun pushPat idx =
                      if idx < 0 then ()
                      else
                        (top := !top - 1;
                         Array.update (pattern, !top, Array.sub (path, idx));
                         pushPat (idx - 1))
                  in
                    pushPat (plen - 1)
                  end

                val () = List.app addReach (Array.sub (upperColRaw, k))
                val d = ref (Array.sub (diagA, k))

                fun solveRow p =
                  if p >= n then ()
                  else
                    let
                      val i = Array.sub (pattern, p)
                      val yi = Array.sub (y, i)
                      val () = Array.update (y, i, 0.0)
                      val lStart = Array.sub (lp, i)
                      val lEnd = Array.sub (lNext, i)
                      fun updateY q =
                        if q >= lEnd then ()
                        else
                          let val r = Array.sub (li, q)
                          in
                            Array.update (y, r, Array.sub (y, r) - RealArray.sub (lx, q) * yi);
                            updateY (q + 1)
                          end
                      val () = updateY lStart
                      val di = RealArray.sub (dVec, i)
                      val lki = yi / di
                      val pos = Array.sub (lNext, i)
                    in
                      d := !d - lki * yi;
                      Array.update (li, pos, k);
                      RealArray.update (lx, pos, lki);
                      Array.update (lNext, i, pos + 1);
                      solveRow (p + 1)
                    end
                val () = solveRow (!top)
                val dk = !d
              in
                if not (Real.isFinite dk) orelse dk <= epsPivot then
                  raise LinAlg.SingularMatrix (whereName ^ ": matrix is not positive definite")
                else
                  (RealArray.update (dVec, k, dk);
                   numStep (k + 1))
              end
          val () = numStep 0
        in
          {n = n,
           perm = perm,
           invPerm = Array.vector invPermArr,
           lp = Array.vector lp,
           li = Array.vector li,
           lx = RealArray.vector lx,
           dVec = RealArray.vector dVec}
        end
    end

  fun solveLdltFactor (f : spd_factor, rhsPerm : real array, solPerm : real array) : unit =
    let
      val n = #n f
      val lp = #lp f
      val li = #li f
      val lx = #lx f
      val dVec = #dVec f
      fun cp i =
        if i >= n then ()
        else (Array.update (solPerm, i, Array.sub (rhsPerm, i)); cp (i + 1))
      val () = cp 0

      fun fwd i =
        if i >= n then ()
        else
          let
            val xi = Array.sub (solPerm, i)
            val s = Vector.sub (lp, i)
            val e = Vector.sub (lp, i + 1)
            fun loop q =
              if q >= e then ()
              else
                let val r = Vector.sub (li, q)
                in
                  Array.update (solPerm, r, Array.sub (solPerm, r) - RealVector.sub (lx, q) * xi);
                  loop (q + 1)
                end
          in
            loop s;
            fwd (i + 1)
          end
      val () = fwd 0

      fun diagSolve i =
        if i >= n then ()
        else (Array.update (solPerm, i, Array.sub (solPerm, i) / RealVector.sub (dVec, i)); diagSolve (i + 1))
      val () = diagSolve 0

      fun bwd i =
        if i < 0 then ()
        else
          let
            val s = Vector.sub (lp, i)
            val e = Vector.sub (lp, i + 1)
            fun loop (q, acc) =
              if q >= e then acc
              else loop (q + 1, acc - RealVector.sub (lx, q) * Array.sub (solPerm, Vector.sub (li, q)))
          in
            Array.update (solPerm, i, loop (s, Array.sub (solPerm, i)));
            bwd (i - 1)
          end
    in
      bwd (n - 1)
    end

  fun factorSparseSpd (a : csr_mat) : spd_factor =
    factorLdlt ("factorSparseSpd", a)

  fun logDetFactor (f : spd_factor) : real =
    let
      val n = #n f
      val dVec = #dVec f
      fun loop (k, acc) =
        if k >= n then acc
        else loop (k + 1, acc + Math.ln (RealVector.sub (dVec, k)))
    in
      loop (0, 0.0)
    end

  fun solveFactor (f : spd_factor, b : real vector) : real vector =
    let
      val n = #n f
    in
      if Vector.length b <> n then
        raise LinAlg.DimensionMismatch "solveFactor: rhs length mismatch"
      else
        let
          val () = checkFiniteVec b
        in
          if n = 0 then Vector.fromList []
          else
            let
              val perm = #perm f
              val bPerm = Array.tabulate (n, fn i => Vector.sub (b, Vector.sub (perm, i)))
              val xPerm = Array.array (n, 0.0)
              val () = solveLdltFactor (f, bPerm, xPerm)
              val x = Array.array (n, 0.0)
              fun unperm i =
                if i >= n then ()
                else (Array.update (x, Vector.sub (perm, i), Array.sub (xPerm, i)); unperm (i + 1))
              val () = unperm 0
            in
              Array.vector x
            end
        end
    end

  fun solveFactorMat (f : spd_factor, bMat : Tensor.f64) : Tensor.f64 =
    let
      val n = #n f
    in
      if Tensor.rank bMat <> 2 orelse Tensor.dim (bMat, 0) <> n then
        raise LinAlg.DimensionMismatch "solveFactorMat: expected rank-2 tensor with n rows"
      else
        let
          val kCols = Tensor.dim (bMat, 1)
          val bv = Tensor.toRealVector bMat
          val () = checkFiniteRealVec bv
        in
          if n = 0 orelse kCols = 0 then
            Tensor.zeros TensorDtype.f64 [n, kCols]
            handle TensorError.TensorError {message, ...} => raise LinAlg.DimensionMismatch message
          else
            let
              val perm = #perm f
              val bPerm = Array.array (n, 0.0)
              val xPerm = Array.array (n, 0.0)
              val out = RealArray.array (n * kCols, 0.0)
              fun colLoop j =
                if j >= kCols then ()
                else
                  let
                    fun load i =
                      if i >= n then ()
                      else
                        let val oi = Vector.sub (perm, i)
                        in
                          Array.update (bPerm, i, RealVector.sub (bv, oi * kCols + j));
                          load (i + 1)
                        end
                    val () = load 0
                    val () = solveLdltFactor (f, bPerm, xPerm)
                    fun store i =
                      if i >= n then ()
                      else
                        let val oi = Vector.sub (perm, i)
                        in
                          RealArray.update (out, oi * kCols + j, Array.sub (xPerm, i));
                          store (i + 1)
                        end
                    val () = store 0
                  in
                    colLoop (j + 1)
                  end
              val () = colLoop 0
            in
              Tensor.fromRealVector ([n, kCols], RealArray.vector out)
              handle TensorError.TensorError {message, ...} => raise LinAlg.DimensionMismatch message
            end
        end
    end

  fun solveSparseSym (a : csr_mat, b : real vector) : real vector =
    let
      val f = factorLdlt ("solveSparseSym", a)
      val n = #n f
      val () =
        if Vector.length b <> n then
          raise LinAlg.DimensionMismatch "solveSparseSym: rhs length mismatch"
        else ()
      val () = checkFiniteVec b
    in
      if n = 0 then
        Vector.fromList []
      else
        let
          val perm = #perm f
          val bPerm = Array.tabulate (n, fn i => Vector.sub (b, Vector.sub (perm, i)))
          val xPerm = Array.array (n, 0.0)
          val () = solveLdltFactor (f, bPerm, xPerm)

          val x = Array.array (n, 0.0)
          fun unperm i =
            if i >= n then ()
            else (Array.update (x, Vector.sub (perm, i), Array.sub (xPerm, i)); unperm (i + 1))
          val () = unperm 0

          (* One step of iterative refinement for high precision *)
          val ax = Array.array (n, 0.0)
          val () = matVecInto (a, x, ax)
          val dxPerm = Array.array (n, 0.0)
          val rPerm = Array.tabulate (n, fn i =>
            let val oi = Vector.sub (perm, i)
            in Vector.sub (b, oi) - Array.sub (ax, oi) end)
          val () = solveLdltFactor (f, rPerm, dxPerm)
          fun addDx i =
            if i >= n then ()
            else
              let
                val oi = Vector.sub (perm, i)
                val dv = Array.sub (dxPerm, i)
              in
                if Real.isFinite dv then Array.update (x, oi, Array.sub (x, oi) + dv) else ();
                addDx (i + 1)
              end
          val () = addDx 0
        in
          Array.vector x
        end
    end

  (* ---- Thick-Restart Lanczos Symmetric Eigensolver ---- *)

  fun symEigenAux (name : string, wantLargest : bool, {k, tol, maxIter, seed} : eigen_options, a : csr_mat) : eigen_result =
    if k < 0 orelse maxIter < 0 orelse not (Real.isFinite tol) orelse tol <= 0.0 then
      raise Domain
    else
      let
        val n = requireSquareSym (name, a)
        val kReq = Int.min (k, n)
      in
        if kReq = 0 then
          {values = Vector.fromList [], vectors = Vector.fromList [], converged = true}
        else if maxIter = 0 then
          {values = Vector.fromList [], vectors = Vector.fromList [], converged = false}
        else if n <= 64 then
          let
            val dense = LinAlg.tabulate (n, n, fn (i, j) =>
              case findInRow (a, i, j) of SOME v => v | NONE => 0.0)
            val {values, vectors} = LinAlg.symEigen dense
            fun idx r = if wantLargest then n - 1 - r else r
            val outVals = Vector.tabulate (kReq, fn r => Vector.sub (values, idx r))
            val outVecs = Vector.tabulate (kReq, fn r =>
              let val col = idx r
              in Vector.tabulate (n, fn i => LinAlg.sub (vectors, i, col)) end)
          in
            {values = outVals, vectors = outVecs, converged = true}
          end
        else
          let
            val mMax = Int.min (n, Int.min (maxIter, Int.max (2 * kReq + 16, 48)))
            val m = Int.max (kReq + 1, mMax)
            val m = Int.min (n, m)
            val rng = ref seed

            fun randUnitVec (arr : real array) =
              let
                fun fill i =
                  if i >= n then ()
                  else
                    let val (r, s) = smNextReal (!rng)
                    in rng := s; Array.update (arr, i, r); fill (i + 1) end
                val () = fill 0
                val nrm = norm2Arr (arr, n)
              in
                if nrm <= 1.0e~300 then Array.update (arr, 0, 1.0)
                else
                  let fun sc i = if i >= n then () else (Array.update (arr, i, Array.sub (arr, i) / nrm); sc (i + 1))
                  in sc 0 end
              end

            (* Orthonormalize `w` against `Q[0 .. count - 1]` using 2-pass CGS (DGKS). *)
            fun orthAgainst (qArr : real array array, count : int, w : real array) : real =
              let
                fun pass () =
                  let
                    fun proj j =
                      if j >= count then ()
                      else
                        let
                          val qj = Array.sub (qArr, j)
                          val c = dotArr (qj, w, n)
                          fun sub i =
                            if i >= n then ()
                            else (Array.update (w, i, Array.sub (w, i) - c * Array.sub (qj, i)); sub (i + 1))
                        in
                          sub 0;
                          proj (j + 1)
                        end
                  in
                    proj 0
                  end
              in
                pass ();
                pass ();
                norm2Arr (w, n)
              end

            fun fillRandomOrth (qArr : real array array, count : int, dst : real array) : bool =
              let
                fun attempt t =
                  if t >= 6 then false
                  else
                    let
                      val () = randUnitVec dst
                      val nrm = orthAgainst (qArr, count, dst)
                    in
                      if nrm > 1.0e~12 then
                        let fun sc i = if i >= n then () else (Array.update (dst, i, Array.sub (dst, i) / nrm); sc (i + 1))
                        in sc 0; true end
                      else attempt (t + 1)
                    end
              in
                attempt 0
              end

            val q = Array.tabulate (m + 1, fn _ => Array.array (n, 0.0))
            val alpha = Array.array (m, 0.0)
            val beta = Array.array (m, 0.0)
            val arrow = Array.array (m, 0.0)
            val w = Array.array (n, 0.0)

            val () = randUnitVec (Array.sub (q, 0))

            val totalSteps = ref 0
            val pKeep = ref 0

            val bestVals = ref (Vector.fromList [])
            val bestVecs = ref (Vector.fromList [])
            val done = ref false
            val converged = ref false

            fun buildRitz (dim : int, p : int) =
              let
                val tMat = LinAlg.tabulate (dim, dim, fn (i, j) =>
                  if i = j then Array.sub (alpha, i)
                  else if p > 0 andalso i < p andalso j = p then Array.sub (arrow, i)
                  else if p > 0 andalso j < p andalso i = p then Array.sub (arrow, j)
                  else if i >= p andalso j = i + 1 then Array.sub (beta, i)
                  else if j >= p andalso i = j + 1 then Array.sub (beta, j)
                  else 0.0)
              in
                LinAlg.symEigen tMat
              end

            fun extractRitzVec (dim : int, ritzVecs : LinAlg.mat, col : int) : real array =
              let
                val out = Array.array (n, 0.0)
                fun accRow l =
                  if l >= dim then ()
                  else
                    let
                      val c = LinAlg.sub (ritzVecs, l, col)
                      val ql = Array.sub (q, l)
                      fun addI i =
                        if i >= n then ()
                        else (Array.update (out, i, Array.sub (out, i) + c * Array.sub (ql, i)); addI (i + 1))
                    in
                      addI 0;
                      accRow (l + 1)
                    end
                val () = accRow 0
                val nrm = norm2Arr (out, n)
              in
                if nrm > 1.0e~300 then
                  let fun sc i = if i >= n then () else (Array.update (out, i, Array.sub (out, i) / nrm); sc (i + 1))
                  in sc 0 end
                else ();
                out
              end

            fun trueResidualsOk (candVals : real vector, candVecs : real array vector) : bool =
              let
                val av = Array.array (n, 0.0)
                fun check r =
                  if r >= kReq then true
                  else
                    let
                      val lam = Vector.sub (candVals, r)
                      val vr = Vector.sub (candVecs, r)
                      val () = matVecInto (a, vr, av)
                      fun diffSq (i, acc) =
                        if i >= n then Math.sqrt acc
                        else
                          let val d = Array.sub (av, i) - lam * Array.sub (vr, i)
                          in diffSq (i + 1, acc + d * d) end
                      val rn = diffSq (0, 0.0)
                    in
                      rn <= tol * Real.max (1.0, Real.abs lam) andalso check (r + 1)
                    end
              in
                check 0
              end
          in
            while not (!done) do (
              let
                val p = !pKeep
                val rem = maxIter - !totalSteps
                val stepLim = Int.min (m, p + rem)
                val actualDim = ref p

                fun expand j =
                  if j >= stepLim then ()
                  else
                    let
                      val qj = Array.sub (q, j)
                      val () = matVecInto (a, qj, w)
                      val () =
                        if p > 0 andalso j = p then
                          let
                            fun subArrow i =
                              if i >= p then ()
                              else
                                let
                                  val si = Array.sub (arrow, i)
                                  val qi = Array.sub (q, i)
                                  fun lp t =
                                    if t >= n then ()
                                    else (Array.update (w, t, Array.sub (w, t) - si * Array.sub (qi, t)); lp (t + 1))
                                in
                                  lp 0;
                                  subArrow (i + 1)
                                end
                          in
                            subArrow 0
                          end
                        else if j > p then
                          let
                            val bPrev = Array.sub (beta, j - 1)
                            val qPrev = Array.sub (q, j - 1)
                            fun lp t =
                              if t >= n then ()
                              else (Array.update (w, t, Array.sub (w, t) - bPrev * Array.sub (qPrev, t)); lp (t + 1))
                          in
                            lp 0
                          end
                        else ()
                      val aj = dotArr (qj, w, n)
                      val () =
                        let fun subAj t =
                              if t >= n then ()
                              else (Array.update (w, t, Array.sub (w, t) - aj * Array.sub (qj, t)); subAj (t + 1))
                        in subAj 0 end
                      val corr = dotArr (qj, w, n)
                      val ajFull = aj + corr
                      val () = Array.update (alpha, j, ajFull)
                      val bj = orthAgainst (q, j + 1, w)
                    in
                      totalSteps := !totalSteps + 1;
                      actualDim := j + 1;
                      if bj <= 1.0e~13 * (Real.abs ajFull + 1.0) then
                        (Array.update (beta, j, 0.0);
                         let
                           val qNext = Array.sub (q, j + 1)
                           fun clr t = if t >= n then () else (Array.update (qNext, t, 0.0); clr (t + 1))
                         in
                           clr 0
                         end;
                         if j + 1 < stepLim then
                           if fillRandomOrth (q, j + 1, Array.sub (q, j + 1)) then expand (j + 1)
                           else ()
                         else ())
                      else
                        (Array.update (beta, j, bj);
                         let
                           val qNext = Array.sub (q, j + 1)
                           fun sc t = if t >= n then () else (Array.update (qNext, t, Array.sub (w, t) / bj); sc (t + 1))
                         in
                           sc 0;
                           expand (j + 1)
                         end)
                    end

                val () = expand p
                val dim = !actualDim
              in
                if dim < kReq then
                  (done := true; converged := false)
                else
                  let
                    val {values = ritzVals, vectors = ritzVecs} = buildRitz (dim, p)
                    fun wantedIdx r = if wantLargest then dim - 1 - r else r
                    val bLast = Array.sub (beta, dim - 1)
                    val estOk =
                      let
                        fun chk r =
                          if r >= kReq then true
                          else
                            let
                              val idx = wantedIdx r
                              val lam = Vector.sub (ritzVals, idx)
                              val est = Real.abs (bLast * LinAlg.sub (ritzVecs, dim - 1, idx))
                            in
                              est <= tol * Real.max (1.0, Real.abs lam) andalso chk (r + 1)
                            end
                      in
                        chk 0
                      end

                    val candVals = Vector.tabulate (kReq, fn r => Vector.sub (ritzVals, wantedIdx r))
                    val candVecs = Vector.tabulate (kReq, fn r => extractRitzVec (dim, ritzVecs, wantedIdx r))
                    val () = bestVals := candVals
                    val () = bestVecs := Vector.map Array.vector candVecs
                  in
                    if (estOk orelse !totalSteps >= maxIter orelse dim = n)
                       andalso trueResidualsOk (candVals, candVecs)
                    then
                      (done := true; converged := true)
                    else if !totalSteps >= maxIter orelse dim < 3 then
                      (done := true; converged := false)
                    else
                      let
                        val pNew = Int.min (dim - 2, Int.max (kReq + 8, 2 * kReq))
                        val newQ = Array.tabulate (pNew, fn i => extractRitzVec (dim, ritzVecs, wantedIdx i))
                        val resVec = Array.tabulate (n, fn t => Array.sub (Array.sub (q, dim), t))
                        fun cpNew i =
                          if i >= pNew then ()
                          else
                            let
                              val src = Array.sub (newQ, i)
                              val dst = Array.sub (q, i)
                              val idx = wantedIdx i
                              val () =
                                let fun lp t = if t >= n then () else (Array.update (dst, t, Array.sub (src, t)); lp (t + 1))
                                in lp 0 end
                              val nrm = orthAgainst (q, i, dst)
                              val () =
                                if nrm > 1.0e~12 then
                                  let fun sc t = if t >= n then () else (Array.update (dst, t, Array.sub (dst, t) / nrm); sc (t + 1))
                                  in sc 0 end
                                else ignore (fillRandomOrth (q, i, dst))
                            in
                              Array.update (alpha, i, Vector.sub (ritzVals, idx));
                              Array.update (arrow, i, bLast * LinAlg.sub (ritzVecs, dim - 1, idx));
                              cpNew (i + 1)
                            end
                        val () = cpNew 0
                        val qp = Array.sub (q, pNew)
                        val () =
                          if Real.abs bLast <= 1.0e~300 then
                            ignore (fillRandomOrth (q, pNew, qp))
                          else
                            let
                              val () =
                                let fun lp t = if t >= n then () else (Array.update (qp, t, Array.sub (resVec, t)); lp (t + 1))
                                in lp 0 end
                              val resNrm = orthAgainst (q, pNew, qp)
                            in
                              if resNrm > 1.0e~12 then
                                let fun sc t = if t >= n then () else (Array.update (qp, t, Array.sub (qp, t) / resNrm); sc (t + 1))
                                in sc 0 end
                              else ignore (fillRandomOrth (q, pNew, qp))
                            end
                      in
                        pKeep := pNew
                      end
                  end
              end
            );
            {values = !bestVals, vectors = !bestVecs, converged = !converged}
          end
      end

  fun symEigenSmallest opts a = symEigenAux ("symEigenSmallest", false, opts, a)
  fun symEigenLargest opts a = symEigenAux ("symEigenLargest", true, opts, a)

  (* ---- Power Iteration ---- *)

  fun powerIteration {tol, maxIter, seed} (opFn : real vector -> real vector, n : int) =
    if n < 0 then
      raise LinAlg.DimensionMismatch "powerIteration: negative dimension"
    else if not (Real.isFinite tol) orelse tol <= 0.0 orelse maxIter < 0 then
      raise Domain
    else if n = 0 then
      {value = 0.0, vector = Vector.fromList [], iterations = 0, converged = true}
    else
      let
        fun initVec st =
          let
            val arr = Array.array (n, 0.0)
            fun fill (i, s) =
              if i >= n then ()
              else
                let val (r, s') = smNextReal s
                in Array.update (arr, i, r); fill (i + 1, s') end
            val () = fill (0, st)
            val nrm = norm2Arr (arr, n)
          in
            if nrm <= 1.0e~300 then
              (Array.update (arr, 0, 1.0); Array.vector arr)
            else
              Vector.tabulate (n, fn i => Array.sub (arr, i) / nrm)
          end

        val v0 = initVec seed

        fun step (iter, v : real vector) =
          let
            val w = opFn v
            val () =
              if Vector.length w <> n then
                raise LinAlg.DimensionMismatch "powerIteration: operator returned wrong vector length"
              else checkFiniteVec w
            val lam =
              let
                fun loop (i, acc) =
                  if i >= n then acc
                  else loop (i + 1, acc + Vector.sub (v, i) * Vector.sub (w, i))
              in
                loop (0, 0.0)
              end
            val rNorm =
              let
                fun loop (i, acc) =
                  if i >= n then Math.sqrt acc
                  else
                    let val d = Vector.sub (w, i) - lam * Vector.sub (v, i)
                    in loop (i + 1, acc + d * d) end
              in
                loop (0, 0.0)
              end
            val iter1 = iter + 1
          in
            if rNorm <= tol * Real.max (1.0, Real.abs lam) then
              {value = lam, vector = v, iterations = iter1, converged = true}
            else
              let
                val wNorm = norm2Vec w
                val sign = if lam < 0.0 then ~1.0 else 1.0
                val vNext =
                  if wNorm <= 1.0e~300 then v
                  else Vector.tabulate (n, fn i => sign * Vector.sub (w, i) / wNorm)
              in
                if iter1 >= maxIter then
                  let
                    val wEnd = opFn vNext
                    val () =
                      if Vector.length wEnd <> n then
                        raise LinAlg.DimensionMismatch "powerIteration: operator returned wrong vector length"
                      else checkFiniteVec wEnd
                    val lamEnd =
                      let
                        fun loop (i, acc) =
                          if i >= n then acc
                          else loop (i + 1, acc + Vector.sub (vNext, i) * Vector.sub (wEnd, i))
                      in
                        loop (0, 0.0)
                      end
                    val rEnd =
                      let
                        fun loop (i, acc) =
                          if i >= n then Math.sqrt acc
                          else
                            let val d = Vector.sub (wEnd, i) - lamEnd * Vector.sub (vNext, i)
                            in loop (i + 1, acc + d * d) end
                      in
                        loop (0, 0.0)
                      end
                  in
                    {value = lamEnd,
                     vector = vNext,
                     iterations = iter1,
                     converged = rEnd <= tol * Real.max (1.0, Real.abs lamEnd)}
                  end
                else
                  step (iter1, vNext)
              end
          end
      in
        if maxIter = 0 then
          {value = 0.0, vector = v0, iterations = 0, converged = false}
        else
          step (0, v0)
      end
end
