(* Internal pure-SML LAPACK Part 1 kernels: direct solvers, LU, Cholesky,
   Bunch-Kaufman LDL^T, tridiagonal/banded solvers, Householder WY QR,
   column-pivoted QR, LQ, RQ, and LAPACK_BACKEND hooks. *)
structure LapackCore =
struct
  structure I = TensorInternal
  structure D = TensorDtypeInternal

  datatype uplo = Upper | Lower
  datatype qr_mode = QrReduced | QrComplete | QrROnly
  datatype svd_mode = SvdReduced | SvdFull
  datatype svd_algo = SvdBidiagQr | SvdJacobi
  datatype gen_eig_type = AxEqLambdaBx | ABxEqLambdaX | BAxEqLambdaX
  datatype matrix_norm = NormFro | NormOne | NormInf | NormTwo | NormNuclear

  type backend = {
    name : string,
    minDim : int,
    dgetrf : (Tensor.f64 -> {p : Tensor.i64, l : Tensor.f64, u : Tensor.f64}) option,
    dpotrf : (uplo * Tensor.f64 -> Tensor.f64) option,
    dgeqrf : (qr_mode * Tensor.f64 -> {q : Tensor.f64, r : Tensor.f64}) option,
    dgesvd : (svd_mode * Tensor.f64 -> {u : Tensor.f64, s : Tensor.f64, vh : Tensor.f64}) option,
    dsyevd : (uplo * Tensor.f64 -> {values : Tensor.f64, vectors : Tensor.f64}) option,
    dgees : (Tensor.f64 -> {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128}) option,
    dgeev : (Tensor.f64 -> {values : Tensor.c128, vectors : Tensor.c128}) option,
    dgges : (Tensor.f64 * Tensor.f64 -> {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64, alpha : Tensor.c128, beta : Tensor.f64}) option,
    dggev : (Tensor.f64 * Tensor.f64 -> {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option}) option,
    zgesvd : (svd_mode * Tensor.c128 -> {u : Tensor.c128, s : Tensor.f64, vh : Tensor.c128}) option,
    zheevd : (uplo * Tensor.c128 -> {values : Tensor.f64, vectors : Tensor.c128}) option,
    zgeev : (Tensor.c128 -> {values : Tensor.c128, vectors : Tensor.c128}) option
  }

  val pureBackend : backend = {
    name = "pure-sml",
    minDim = 0,
    dgetrf = NONE, dpotrf = NONE, dgeqrf = NONE, dgesvd = NONE,
    dsyevd = NONE, dgees = NONE, dgeev = NONE, dgges = NONE,
    dggev = NONE, zgesvd = NONE, zheevd = NONE, zgeev = NONE
  }

  val activeBackend : backend ref = ref pureBackend
  fun currentBackend () = !activeBackend
  fun registerBackend b = activeBackend := b
  fun withBackend b f =
    let
      val prev = !activeBackend
      val () = activeBackend := b
      val res = f () handle ex => (activeBackend := prev; raise ex)
    in
      activeBackend := prev;
      res
    end

  (* ---- Shared Numeric & Validation Helpers ---- *)

  val machEps : real = 2.220446049250313e~16

  fun checkSupportedFloatOrComplex (opName : string, dt : 'a TensorDtype.dtype) : unit =
    case D.id dt of
      D.F64 => ()
    | D.F32 => ()
    | D.C128 => ()
    | D.C64 => ()
    | _ => TensorError.fail (TensorError.UnsupportedDtype,
             opName ^ ": requires F64, F32, C128, or C64, got " ^ D.name dt)

  fun checkSameDtype (opName : string, a : 'a Tensor.t, b : 'b Tensor.t) : unit =
    if I.sameId (I.dtypeId a, I.dtypeId b) then ()
    else TensorError.fail (TensorError.DtypeMismatch,
           opName ^ ": dtype mismatch (" ^ TensorDtype.idName (I.dtypeId a) ^ " vs "
           ^ TensorDtype.idName (I.dtypeId b) ^ ")")

  fun checkFinite (opName : string, x : 'a Tensor.t) : unit =
    let
      val m = Tensor.isFinite x
      val ok = Tensor.item (Tensor.all {axes = NONE, keepdims = false} m)
    in
      if ok then ()
      else TensorError.fail (TensorError.NonFiniteInput, opName ^ ": input contains NaN or Inf")
    end

  fun cHypot (a : real, b : real) : real =
    let
      val aa = Real.abs a
      val bb = Real.abs b
    in
      if not (Real.isFinite aa) orelse not (Real.isFinite bb) then
        if Real.isNan aa orelse Real.isNan bb then 0.0 / 0.0 else Real.posInf
      else if aa < bb then
        if Real.== (bb, 0.0) then 0.0 else let val r = aa / bb in bb * Math.sqrt (1.0 + r * r) end
      else
        if Real.== (aa, 0.0) then 0.0 else let val r = bb / aa in aa * Math.sqrt (1.0 + r * r) end
    end

  fun cAdd ({re = a, im = b} : TensorDtype.complex128, {re = c, im = d} : TensorDtype.complex128) =
    {re = a + c, im = b + d}
  fun cSub ({re = a, im = b} : TensorDtype.complex128, {re = c, im = d} : TensorDtype.complex128) =
    {re = a - c, im = b - d}
  fun cMul ({re = a, im = b} : TensorDtype.complex128, {re = c, im = d} : TensorDtype.complex128) =
    {re = a * c - b * d, im = a * d + b * c}
  fun cNeg ({re, im} : TensorDtype.complex128) = {re = ~re, im = ~im}
  fun cConj ({re, im} : TensorDtype.complex128) = {re = re, im = ~im}
  fun cAbs ({re, im} : TensorDtype.complex128) = cHypot (re, im)
  fun cZero () : TensorDtype.complex128 = {re = 0.0, im = 0.0}
  fun cOne () : TensorDtype.complex128 = {re = 1.0, im = 0.0}
  fun cIsZero ({re, im} : TensorDtype.complex128) = Real.== (re, 0.0) andalso Real.== (im, 0.0)
  fun cDiv (z1 : TensorDtype.complex128, z2 : TensorDtype.complex128) : TensorDtype.complex128 =
    case D.fieldOps TensorDtype.c128 of
      SOME fops => #div fops (z1, z2)
    | NONE => {re = 0.0 / 0.0, im = 0.0 / 0.0}

  fun upcastFloatOrComplex (x : 'a Tensor.t) : bool * Tensor.f64 * Tensor.c128 =
    let
      val id = I.dtypeId x
    in
      if id = D.F64 orelse id = D.F32 then
        (false, Tensor.cast TensorDtype.f64 x, Tensor.zeros TensorDtype.c128 [])
      else
        (true, Tensor.zeros TensorDtype.f64 [], Tensor.cast TensorDtype.c128 x)
    end

  fun downcastTo (dt : 'a TensorDtype.dtype, isC : bool, r : Tensor.f64, c : Tensor.c128) : 'a Tensor.t =
    if isC then Tensor.cast dt c else Tensor.cast dt r

  (* ---- Batched Dispatch Helpers ---- *)

  fun batchSplit2D (opName : string, x : 'a Tensor.t)
    : int list * int * int * int * 'a Tensor.t =
    let
      val rk = I.rank x
      val () =
        if rk < 2 then
          TensorError.fail (TensorError.ShapeMismatch,
            opName ^ ": expected rank >= 2, got rank " ^ Int.toString rk)
        else ()
      val shp = I.shape x
      val bShp = List.take (shp, rk - 2)
      val m = List.nth (shp, rk - 2)
      val n = List.nth (shp, rk - 1)
      val bCount = List.foldl op * 1 bShp
      val x3 = I.reshape (x, [bCount, m, n])
    in
      (bShp, bCount, m, n, x3)
    end

  fun batchMap2D (opName : string, x : 'a Tensor.t, outTail : int list, outDt : 'b TensorDtype.dtype,
                  f2d : 'a Tensor.t -> 'b Tensor.t) : 'b Tensor.t =
    let
      val (bShp, bCount, _, _, x3) = batchSplit2D (opName, x)
      val outShp = bShp @ outTail
      val _ = I.validateShape outShp
    in
      if bCount = 0 then I.zeros outDt outShp
      else if bCount = 1 then
        let val res2 = f2d (I.slice (x3, [I.Idx 0]))
        in I.reshape (res2, outShp) end
      else
        let
          val slices = List.tabulate (bCount, fn b => f2d (I.slice (x3, [I.Idx b])))
          val stacked = Tensor.stack {axis = 0} slices
        in
          I.reshape (stacked, outShp)
        end
    end

  (* ---- LU Factorization (Blocked Right-Looking, nb = 32) ---- *)

  val luBlock : int = 32

  fun getrf2DF64 (a : Tensor.f64) : {p : Tensor.i64, l : Tensor.f64, u : Tensor.f64, sign : real} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val k = Int.min (m, n)
      val bk = !activeBackend
    in
      case (m = n andalso Int.min (m, n) >= #minDim bk, #dgetrf bk) of
        (true, SOME cb) =>
          let
            val {p, l, u} = cb a
            val pv = I.toVector p
            val () =
              if Vector.length pv <> m then
                TensorError.fail (TensorError.BackendFailure, "dgetrf backend returned permutation of wrong length")
              else ()
            val seen = Array.array (m, false)
            fun parity i =
              if i >= m then 0
              else if Array.sub (seen, i) then parity (i + 1)
              else
                let
                  fun cyc (cur, len) =
                    if cur < 0 orelse cur >= m then
                      TensorError.fail (TensorError.BackendFailure, "dgetrf backend returned out-of-range pivot index")
                    else if Array.sub (seen, cur) then len
                    else (Array.update (seen, cur, true); cyc (Int64.toInt (Vector.sub (pv, cur)), len + 1))
                in (cyc (i, 0) - 1) + parity (i + 1) end
            val sgn = if m = 0 orelse parity 0 mod 2 = 0 then 1.0 else ~1.0
          in
            {p = p, l = l, u = u, sign = sgn}
          end
      | _ =>
          if m = 0 orelse n = 0 then
            {p = Tensor.arangeInt {start = 0, stop = m, step = 1},
             l = I.slice (Tensor.identity TensorDtype.f64 m, [I.All, I.Range {start = SOME 0, stop = SOME k, step = SOME 1}]),
             u = Tensor.zeros TensorDtype.f64 [k, n],
             sign = 1.0}
          else
            let
              val av = I.toRealVector a
              val work = RealArray.array (m * n, 0.0)
              val () = RealArray.copyVec {src = av, dst = work, di = 0}
              val perm = Array.tabulate (m, fn i => i)
              val sgnRef = ref 1.0

              fun swapRows (r1 : int, r2 : int) : unit =
                if r1 = r2 then ()
                else
                  let
                    val t = Array.sub (perm, r1)
                    val () = Array.update (perm, r1, Array.sub (perm, r2))
                    val () = Array.update (perm, r2, t)
                    val () = sgnRef := ~ (!sgnRef)
                    val b1 = r1 * n
                    val b2 = r2 * n
                    fun sw c =
                      if c >= n then ()
                      else
                        let val v = RealArray.sub (work, b1 + c)
                        in RealArray.update (work, b1 + c, RealArray.sub (work, b2 + c));
                           RealArray.update (work, b2 + c, v);
                           sw (c + 1) end
                  in sw 0 end

              fun panelLU (j : int, jb : int) : unit =
                let
                  val endCol = j + jb
                  fun colStep col =
                    if col >= endCol then ()
                    else
                      let
                        fun findPiv (r, bestR, bestV) =
                          if r >= m then bestR
                          else
                            let val v = Real.abs (RealArray.sub (work, r * n + col))
                            in if v > bestV then findPiv (r + 1, r, v) else findPiv (r + 1, bestR, bestV) end
                        val piv = findPiv (col + 1, col, Real.abs (RealArray.sub (work, col * n + col)))
                        val () = swapRows (col, piv)
                        val diag = RealArray.sub (work, col * n + col)
                        val () =
                          if not (Real.== (diag, 0.0)) then
                            let
                              fun scaleR r =
                                if r >= m then ()
                                else (RealArray.update (work, r * n + col, RealArray.sub (work, r * n + col) / diag);
                                      scaleR (r + 1))
                              val () = scaleR (col + 1)
                              fun updR r =
                                if r >= m then ()
                                else
                                  let
                                    val lik = RealArray.sub (work, r * n + col)
                                    val rb = r * n
                                    val cb = col * n
                                    fun updC c =
                                      if c >= endCol then ()
                                      else (RealArray.update (work, rb + c, RealArray.sub (work, rb + c) - lik * RealArray.sub (work, cb + c));
                                            updC (c + 1))
                                  in updC (col + 1); updR (r + 1) end
                            in updR (col + 1) end
                          else ()
                      in
                        colStep (col + 1)
                      end
                in
                  colStep j
                end

              fun blockLoop j =
                if j >= k then ()
                else
                  let
                    val jb = Int.min (luBlock, k - j)
                    val () = panelLU (j, jb)
                    val jEnd = j + jb
                  in
                    if jEnd < n then
                      let
                        (* View slices on `work` via Tensor.fromRealVector snapshot for Blas.trsm + gemm *)
                        val wTensor = I.fromRealVector ([m, n], RealArray.vector work)
                        val rJ = I.Range {start = SOME j, stop = SOME jEnd, step = SOME 1}
                        val cRest = I.Range {start = SOME jEnd, stop = NONE, step = SOME 1}
                        val l11 = I.slice (wTensor, [rJ, rJ])
                        val a12 = I.slice (wTensor, [rJ, cRest])
                        val u12 = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.NoTrans, diag = Blas.UnitDiag, alpha = 1.0} (l11, a12)
                        val u12Vec = I.toRealVector u12
                        val colsRest = n - jEnd
                        fun wrU12 r =
                          if r >= jb then ()
                          else
                            let
                              val dstB = (j + r) * n + jEnd
                              val srcB = r * colsRest
                              fun wc c = if c >= colsRest then () else (RealArray.update (work, dstB + c, RealVector.sub (u12Vec, srcB + c)); wc (c + 1))
                            in wc 0; wrU12 (r + 1) end
                        val () = wrU12 0
                      in
                        if jEnd < m then
                          let
                            val rBot = I.Range {start = SOME jEnd, stop = NONE, step = SOME 1}
                            val l21 = I.slice (wTensor, [rBot, rJ])
                            val a22 = I.slice (wTensor, [rBot, cRest])
                            val a22Upd = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = ~1.0, a = l21, b = u12, beta = 1.0, c = SOME a22}
                            val a22Vec = I.toRealVector a22Upd
                            val rowsBot = m - jEnd
                            fun wrA22 r =
                              if r >= rowsBot then ()
                              else
                                let
                                  val dstB = (jEnd + r) * n + jEnd
                                  val srcB = r * colsRest
                                  fun wc c = if c >= colsRest then () else (RealArray.update (work, dstB + c, RealVector.sub (a22Vec, srcB + c)); wc (c + 1))
                                in wc 0; wrA22 (r + 1) end
                          in wrA22 0 end
                        else ()
                      end
                    else ();
                    blockLoop jEnd
                  end

              val () = blockLoop 0
              val lArr = RealArray.array (m * k, 0.0)
              val uArr = RealArray.array (k * n, 0.0)
              fun extractL i =
                if i >= m then ()
                else
                  let
                    fun col j =
                      if j >= k then ()
                      else
                        (if i = j then RealArray.update (lArr, i * k + j, 1.0)
                         else if i > j then RealArray.update (lArr, i * k + j, RealArray.sub (work, i * n + j))
                         else ();
                         col (j + 1))
                  in col 0; extractL (i + 1) end
              fun extractU i =
                if i >= k then ()
                else
                  let
                    fun col j =
                      if j >= n then ()
                      else
                        (if i <= j then RealArray.update (uArr, i * n + j, RealArray.sub (work, i * n + j)) else ();
                         col (j + 1))
                  in col 0; extractU (i + 1) end
              val () = extractL 0
              val () = extractU 0
              val pTensor = I.fromVector TensorDtype.i64 ([m], Vector.tabulate (m, fn i => Int64.fromInt (Array.sub (perm, i))))
            in
              {p = pTensor,
               l = I.fromRealVector ([m, k], RealArray.vector lArr),
               u = I.fromRealVector ([k, n], RealArray.vector uArr),
               sign = !sgnRef}
            end
    end

  fun getrf2DC128 (a : Tensor.c128) : {p : Tensor.i64, l : Tensor.c128, u : Tensor.c128, sign : real} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val k = Int.min (m, n)
    in
      if m = 0 orelse n = 0 then
        {p = Tensor.arangeInt {start = 0, stop = m, step = 1},
         l = I.slice (Tensor.identity TensorDtype.c128 m, [I.All, I.Range {start = SOME 0, stop = SOME k, step = SOME 1}]),
         u = Tensor.zeros TensorDtype.c128 [k, n],
         sign = 1.0}
      else
        let
          val av = case I.store (I.contiguous a) of D.SReal64 v => v | _ => RealVector.fromList []
          val work = RealArray.array (2 * m * n, 0.0)
          val () = RealArray.copyVec {src = av, dst = work, di = 0}
          val perm = Array.tabulate (m, fn i => i)
          val sgnRef = ref 1.0
          fun getZ (r, c) =
            let val p = 2 * (r * n + c)
            in {re = RealArray.sub (work, p), im = RealArray.sub (work, p + 1)} end
          fun setZ (r, c, {re, im} : TensorDtype.complex128) =
            let val p = 2 * (r * n + c)
            in RealArray.update (work, p, re); RealArray.update (work, p + 1, im) end
          fun swapRows (r1, r2) =
            if r1 = r2 then ()
            else
              let
                val t = Array.sub (perm, r1)
                val () = Array.update (perm, r1, Array.sub (perm, r2))
                val () = Array.update (perm, r2, t)
                val () = sgnRef := ~ (!sgnRef)
                fun sw c =
                  if c >= n then ()
                  else let val z = getZ (r1, c) in setZ (r1, c, getZ (r2, c)); setZ (r2, c, z); sw (c + 1) end
              in sw 0 end

          fun panelLU (j, jb) =
            let
              val endCol = j + jb
              fun colStep col =
                if col >= endCol then ()
                else
                  let
                    fun findPiv (r, bestR, bestV) =
                      if r >= m then bestR
                      else let val v = cAbs (getZ (r, col)) in if v > bestV then findPiv (r + 1, r, v) else findPiv (r + 1, bestR, bestV) end
                    val piv = findPiv (col + 1, col, cAbs (getZ (col, col)))
                    val () = swapRows (col, piv)
                    val diag = getZ (col, col)
                    val () =
                      if not (cIsZero diag) then
                        let
                          fun scaleR r =
                            if r >= m then ()
                            else (setZ (r, col, cDiv (getZ (r, col), diag)); scaleR (r + 1))
                          val () = scaleR (col + 1)
                          fun updR r =
                            if r >= m then ()
                            else
                              let
                                val lik = getZ (r, col)
                                fun updC c =
                                  if c >= endCol then ()
                                  else (setZ (r, c, cSub (getZ (r, c), cMul (lik, getZ (col, c)))); updC (c + 1))
                              in updC (col + 1); updR (r + 1) end
                        in updR (col + 1) end
                      else ()
                  in colStep (col + 1) end
            in colStep j end

          fun blockLoop j =
            if j >= k then ()
            else
              let
                val jb = Int.min (luBlock, k - j)
                val () = panelLU (j, jb)
                val jEnd = j + jb
              in
                if jEnd < n then
                  let
                    val wTensor = I.makeRaw {dtype = TensorDtype.c128, shape = [m, n], strides = [n, 1],
                                             offset = 0, size = m * n, cap = m * n, store = D.SReal64 (RealArray.vector work)}
                    val rJ = I.Range {start = SOME j, stop = SOME jEnd, step = SOME 1}
                    val cRest = I.Range {start = SOME jEnd, stop = NONE, step = SOME 1}
                    val l11 = I.slice (wTensor, [rJ, rJ])
                    val a12 = I.slice (wTensor, [rJ, cRest])
                    val u12 = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.NoTrans, diag = Blas.UnitDiag, alpha = cOne ()} (l11, a12)
                    val u12Vec = case I.store (I.contiguous u12) of D.SReal64 v => v | _ => RealVector.fromList []
                    val colsRest = n - jEnd
                    fun wrU12 r =
                      if r >= jb then ()
                      else
                        let fun wc c = if c >= colsRest then () else
                              let val sp = 2 * (r * colsRest + c)
                              in setZ (j + r, jEnd + c, {re = RealVector.sub (u12Vec, sp), im = RealVector.sub (u12Vec, sp + 1)}); wc (c + 1) end
                        in wc 0; wrU12 (r + 1) end
                    val () = wrU12 0
                  in
                    if jEnd < m then
                      let
                        val rBot = I.Range {start = SOME jEnd, stop = NONE, step = SOME 1}
                        val l21 = I.slice (wTensor, [rBot, rJ])
                        val a22 = I.slice (wTensor, [rBot, cRest])
                        val a22Upd = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = {re = ~1.0, im = 0.0}, a = l21, b = u12, beta = cOne (), c = SOME a22}
                        val a22Vec = case I.store (I.contiguous a22Upd) of D.SReal64 v => v | _ => RealVector.fromList []
                        val rowsBot = m - jEnd
                        fun wrA22 r =
                          if r >= rowsBot then ()
                          else
                            let fun wc c = if c >= colsRest then () else
                                  let val sp = 2 * (r * colsRest + c)
                                  in setZ (jEnd + r, jEnd + c, {re = RealVector.sub (a22Vec, sp), im = RealVector.sub (a22Vec, sp + 1)}); wc (c + 1) end
                            in wc 0; wrA22 (r + 1) end
                      in wrA22 0 end
                    else ()
                  end
                else ();
                blockLoop jEnd
              end

          val () = blockLoop 0
          val lArr = RealArray.array (2 * m * k, 0.0)
          val uArr = RealArray.array (2 * k * n, 0.0)
          fun extractL i =
            if i >= m then ()
            else
              let fun col j = if j >= k then () else
                    let val dp = 2 * (i * k + j)
                    in if i = j then RealArray.update (lArr, dp, 1.0)
                       else if i > j then
                         let val {re, im} = getZ (i, j)
                         in RealArray.update (lArr, dp, re); RealArray.update (lArr, dp + 1, im) end
                       else ();
                       col (j + 1) end
              in col 0; extractL (i + 1) end
          fun extractU i =
            if i >= k then ()
            else
              let fun col j = if j >= n then () else
                    let val dp = 2 * (i * n + j)
                    in if i <= j then
                         let val {re, im} = getZ (i, j)
                         in RealArray.update (uArr, dp, re); RealArray.update (uArr, dp + 1, im) end
                       else ();
                       col (j + 1) end
              in col 0; extractU (i + 1) end
          val () = extractL 0
          val () = extractU 0
          val pTensor = I.fromVector TensorDtype.i64 ([m], Vector.tabulate (m, fn i => Int64.fromInt (Array.sub (perm, i))))
        in
          {p = pTensor,
           l = I.makeRaw {dtype = TensorDtype.c128, shape = [m, k], strides = [k, 1], offset = 0, size = m * k, cap = m * k, store = D.SReal64 (RealArray.vector lArr)},
           u = I.makeRaw {dtype = TensorDtype.c128, shape = [k, n], strides = [n, 1], offset = 0, size = k * n, cap = k * n, store = D.SReal64 (RealArray.vector uArr)},
           sign = !sgnRef}
        end
    end

  fun solve2DF64 (a : Tensor.f64, b : Tensor.f64) : Tensor.f64 =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "solve: matrix a must be square") else ()
      val (rb, cb) = case I.shape b of [r, c] => (r, c) | _ => (0, 0)
      val () = if rb <> n then TensorError.fail (TensorError.ShapeMismatch, "solve: rhs row count mismatch") else ()
    in
      if n = 0 then Tensor.zeros TensorDtype.f64 [0, cb]
      else
        let
          val {p, l, u, ...} = getrf2DF64 a
          val () =
            let
              fun chk i =
                if i >= n then ()
                else
                  let val d = Tensor.get (u, [i, i])
                  in
                    if not (Real.isFinite d) orelse Real.== (d, 0.0) then
                      TensorError.fail (TensorError.SingularMatrix, "solve: singular matrix at pivot " ^ Int.toString i)
                    else chk (i + 1)
                  end
            in chk 0 end
          val bp = Tensor.take {axis = SOME 0} (b, p)
          val y = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.NoTrans, diag = Blas.UnitDiag, alpha = 1.0} (l, bp)
        in
          Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = 1.0} (u, y)
        end
    end

  fun solve2DC128 (a : Tensor.c128, b : Tensor.c128) : Tensor.c128 =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "solve: matrix a must be square") else ()
      val (rb, cb) = case I.shape b of [r, c] => (r, c) | _ => (0, 0)
      val () = if rb <> n then TensorError.fail (TensorError.ShapeMismatch, "solve: rhs row count mismatch") else ()
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, cb]
      else
        let
          val {p, l, u, ...} = getrf2DC128 a
          val () =
            let
              fun chk i =
                if i >= n then ()
                else
                  let val d = Tensor.get (u, [i, i])
                  in
                    if not (Real.isFinite (#re d)) orelse not (Real.isFinite (#im d)) orelse cIsZero d then
                      TensorError.fail (TensorError.SingularMatrix, "solve: singular matrix at pivot " ^ Int.toString i)
                    else chk (i + 1)
                  end
            in chk 0 end
          val bp = Tensor.take {axis = SOME 0} (b, p)
          val y = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.NoTrans, diag = Blas.UnitDiag, alpha = cOne ()} (l, bp)
        in
          Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = cOne ()} (u, y)
        end
    end

  (* ---- Blocked Cholesky (potrf) ---- *)

  val cholBlock : int = 32

  fun potrf2DF64 (up : uplo, a : Tensor.f64) : Tensor.f64 =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "cholesky: matrix must be square") else ()
      val bk = !activeBackend
    in
      case (n >= #minDim bk, #dpotrf bk) of
        (true, SOME cb) => cb (up, a)
      | _ =>
          if n = 0 then Tensor.zeros TensorDtype.f64 [0, 0]
          else
            let
              val av = I.toRealVector a
              val work = RealArray.array (n * n, 0.0)
              val () = RealArray.copyVec {src = av, dst = work, di = 0}
              (* Zero opposite triangle cleanly *)
              val () =
                let
                  fun zRow i = if i >= n then () else
                    let fun zCol j = if j >= n then () else
                          (case up of
                             Lower => if j > i then RealArray.update (work, i * n + j, 0.0) else ()
                           | Upper => if i > j then RealArray.update (work, i * n + j, 0.0) else ();
                           zCol (j + 1))
                    in zCol 0; zRow (i + 1) end
                in zRow 0 end

              fun unblockedLower (j0 : int, jb : int) : unit =
                let
                  val jEnd = j0 + jb
                  fun step j =
                    if j >= jEnd then ()
                    else
                      let
                        val diag0 = RealArray.sub (work, j * n + j)
                        fun sumSq (k, acc) =
                          if k >= j then acc
                          else let val v = RealArray.sub (work, j * n + k) in sumSq (k + 1, acc + v * v) end
                        val d = diag0 - sumSq (j0, 0.0)
                        val () =
                          if not (Real.isFinite d) orelse d <= 0.0 then
                            TensorError.fail (TensorError.NotPositiveDefinite,
                              "cholesky: leading minor of order " ^ Int.toString (j + 1) ^ " is not positive definite")
                          else ()
                        val ljj = Math.sqrt d
                        val () = RealArray.update (work, j * n + j, ljj)
                        fun colStep i =
                          if i >= jEnd then ()
                          else
                            let
                              fun dot (k, acc) =
                                if k >= j then acc
                                else dot (k + 1, acc + RealArray.sub (work, i * n + k) * RealArray.sub (work, j * n + k))
                              val lij = (RealArray.sub (work, i * n + j) - dot (j0, 0.0)) / ljj
                            in
                              RealArray.update (work, i * n + j, lij);
                              colStep (i + 1)
                            end
                      in
                        colStep (j + 1);
                        step (j + 1)
                      end
                in step j0 end

              fun unblockedUpper (j0 : int, jb : int) : unit =
                let
                  val jEnd = j0 + jb
                  fun step j =
                    if j >= jEnd then ()
                    else
                      let
                        val diag0 = RealArray.sub (work, j * n + j)
                        fun sumSq (k, acc) =
                          if k >= j then acc
                          else let val v = RealArray.sub (work, k * n + j) in sumSq (k + 1, acc + v * v) end
                        val d = diag0 - sumSq (j0, 0.0)
                        val () =
                          if not (Real.isFinite d) orelse d <= 0.0 then
                            TensorError.fail (TensorError.NotPositiveDefinite,
                              "cholesky: leading minor of order " ^ Int.toString (j + 1) ^ " is not positive definite")
                          else ()
                        val ujj = Math.sqrt d
                        val () = RealArray.update (work, j * n + j, ujj)
                        fun colStep i =
                          if i >= jEnd then ()
                          else
                            let
                              fun dot (k, acc) =
                                if k >= j then acc
                                else dot (k + 1, acc + RealArray.sub (work, k * n + j) * RealArray.sub (work, k * n + i))
                              val uji = (RealArray.sub (work, j * n + i) - dot (j0, 0.0)) / ujj
                            in
                              RealArray.update (work, j * n + i, uji);
                              colStep (i + 1)
                            end
                      in
                        colStep (j + 1);
                        step (j + 1)
                      end
                in step j0 end

              fun blockLoop j =
                if j >= n then ()
                else
                  let
                    val jb = Int.min (cholBlock, n - j)
                    val jEnd = j + jb
                    val () = case up of Lower => unblockedLower (j, jb) | Upper => unblockedUpper (j, jb)
                  in
                    if jEnd < n then
                      let
                        val wTensor = I.fromRealVector ([n, n], RealArray.vector work)
                        val rJ = I.Range {start = SOME j, stop = SOME jEnd, step = SOME 1}
                        val rRest = I.Range {start = SOME jEnd, stop = NONE, step = SOME 1}
                        val rem = n - jEnd
                      in
                        case up of
                          Lower =>
                            let
                              val l11 = I.slice (wTensor, [rJ, rJ])
                              val a21 = I.slice (wTensor, [rRest, rJ])
                              val l21 = Blas.trsm {side = Blas.Right, uplo = Blas.Lower, trans = Blas.Trans, diag = Blas.NonUnit, alpha = 1.0} (l11, a21)
                              val l21Vec = I.toRealVector l21
                              fun wrL21 r = if r >= rem then () else
                                let fun wc c = if c >= jb then () else
                                      (RealArray.update (work, (jEnd + r) * n + j + c, RealVector.sub (l21Vec, r * jb + c));
                                       wc (c + 1))
                                in wc 0; wrL21 (r + 1) end
                              val () = wrL21 0
                              val a22 = I.slice (wTensor, [rRest, rRest])
                              val a22Upd = Blas.syrk {uplo = Blas.Lower, trans = Blas.NoTrans, alpha = ~1.0, a = l21, beta = 1.0, c = SOME a22}
                              val a22Vec = I.toRealVector a22Upd
                              fun wrA22 r = if r >= rem then () else
                                let fun wc c = if c > r then () else
                                      (RealArray.update (work, (jEnd + r) * n + jEnd + c, RealVector.sub (a22Vec, r * rem + c));
                                       wc (c + 1))
                                in wc 0; wrA22 (r + 1) end
                            in wrA22 0 end
                        | Upper =>
                            let
                              val u11 = I.slice (wTensor, [rJ, rJ])
                              val a12 = I.slice (wTensor, [rJ, rRest])
                              val u12 = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.Trans, diag = Blas.NonUnit, alpha = 1.0} (u11, a12)
                              val u12Vec = I.toRealVector u12
                              fun wrU12 r = if r >= jb then () else
                                let fun wc c = if c >= rem then () else
                                      (RealArray.update (work, (j + r) * n + jEnd + c, RealVector.sub (u12Vec, r * rem + c));
                                       wc (c + 1))
                                in wc 0; wrU12 (r + 1) end
                              val () = wrU12 0
                              val a22 = I.slice (wTensor, [rRest, rRest])
                              val a22Upd = Blas.syrk {uplo = Blas.Upper, trans = Blas.Trans, alpha = ~1.0, a = u12, beta = 1.0, c = SOME a22}
                              val a22Vec = I.toRealVector a22Upd
                              fun wrA22 r = if r >= rem then () else
                                let fun wc c = if c >= rem then () else
                                      (if c >= r then RealArray.update (work, (jEnd + r) * n + jEnd + c, RealVector.sub (a22Vec, r * rem + c)) else ();
                                       wc (c + 1))
                                in wc 0; wrA22 (r + 1) end
                            in wrA22 0 end
                      end
                    else ();
                    blockLoop jEnd
                  end
              val () = blockLoop 0
            in
              I.fromRealVector ([n, n], RealArray.vector work)
            end
    end

  fun potrf2DC128 (up : uplo, a : Tensor.c128) : Tensor.c128 =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "cholesky: matrix must be square") else ()
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, 0]
      else
        let
          val av = case I.store (I.contiguous a) of D.SReal64 v => v | _ => RealVector.fromList []
          val work = RealArray.array (2 * n * n, 0.0)
          val () = RealArray.copyVec {src = av, dst = work, di = 0}
          fun getZ (r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (work, p), im = RealArray.sub (work, p + 1)} end
          fun setZ (r, c, {re, im} : TensorDtype.complex128) =
            let val p = 2 * (r * n + c) in RealArray.update (work, p, re); RealArray.update (work, p + 1, im) end
          val () =
            let
              fun zRow i = if i >= n then () else
                let fun zCol j = if j >= n then () else
                      (case up of
                         Lower => if j > i then setZ (i, j, cZero ()) else ()
                       | Upper => if i > j then setZ (i, j, cZero ()) else ();
                       zCol (j + 1))
                in zCol 0; zRow (i + 1) end
            in zRow 0 end

          fun unblockedLower (j0, jb) =
            let
              val jEnd = j0 + jb
              fun step j =
                if j >= jEnd then ()
                else
                  let
                    val diag0 = #re (getZ (j, j))
                    fun sumSq (k, acc) =
                      if k >= j then acc
                      else let val {re, im} = getZ (j, k) in sumSq (k + 1, acc + re * re + im * im) end
                    val d = diag0 - sumSq (j0, 0.0)
                    val () =
                      if not (Real.isFinite d) orelse d <= 0.0 then
                        TensorError.fail (TensorError.NotPositiveDefinite,
                          "cholesky: leading minor of order " ^ Int.toString (j + 1) ^ " is not positive definite")
                      else ()
                    val ljj = Math.sqrt d
                    val () = setZ (j, j, {re = ljj, im = 0.0})
                    fun colStep i =
                      if i >= jEnd then ()
                      else
                        let
                          fun dot (k, acc) =
                            if k >= j then acc
                            else dot (k + 1, cAdd (acc, cMul (getZ (i, k), cConj (getZ (j, k)))))
                          val num = cSub (getZ (i, j), dot (j0, cZero ()))
                        in
                          setZ (i, j, {re = #re num / ljj, im = #im num / ljj});
                          colStep (i + 1)
                        end
                  in colStep (j + 1); step (j + 1) end
            in step j0 end

          fun unblockedUpper (j0, jb) =
            let
              val jEnd = j0 + jb
              fun step j =
                if j >= jEnd then ()
                else
                  let
                    val diag0 = #re (getZ (j, j))
                    fun sumSq (k, acc) =
                      if k >= j then acc
                      else let val {re, im} = getZ (k, j) in sumSq (k + 1, acc + re * re + im * im) end
                    val d = diag0 - sumSq (j0, 0.0)
                    val () =
                      if not (Real.isFinite d) orelse d <= 0.0 then
                        TensorError.fail (TensorError.NotPositiveDefinite,
                          "cholesky: leading minor of order " ^ Int.toString (j + 1) ^ " is not positive definite")
                      else ()
                    val ujj = Math.sqrt d
                    val () = setZ (j, j, {re = ujj, im = 0.0})
                    fun colStep i =
                      if i >= jEnd then ()
                      else
                        let
                          fun dot (k, acc) =
                            if k >= j then acc
                            else dot (k + 1, cAdd (acc, cMul (cConj (getZ (k, j)), getZ (k, i))))
                          val num = cSub (getZ (j, i), dot (j0, cZero ()))
                        in
                          setZ (j, i, {re = #re num / ujj, im = #im num / ujj});
                          colStep (i + 1)
                        end
                  in colStep (j + 1); step (j + 1) end
            in step j0 end

          fun blockLoop j =
            if j >= n then ()
            else
              let
                val jb = Int.min (cholBlock, n - j)
                val jEnd = j + jb
                val () = case up of Lower => unblockedLower (j, jb) | Upper => unblockedUpper (j, jb)
              in
                if jEnd < n then
                  let
                    val wTensor = I.makeRaw {dtype = TensorDtype.c128, shape = [n, n], strides = [n, 1],
                                             offset = 0, size = n * n, cap = n * n, store = D.SReal64 (RealArray.vector work)}
                    val rJ = I.Range {start = SOME j, stop = SOME jEnd, step = SOME 1}
                    val rRest = I.Range {start = SOME jEnd, stop = NONE, step = SOME 1}
                    val rem = n - jEnd
                  in
                    case up of
                      Lower =>
                        let
                          val l11 = I.slice (wTensor, [rJ, rJ])
                          val a21 = I.slice (wTensor, [rRest, rJ])
                          val l21 = Blas.trsm {side = Blas.Right, uplo = Blas.Lower, trans = Blas.ConjTrans, diag = Blas.NonUnit, alpha = cOne ()} (l11, a21)
                          val l21Vec = case I.store (I.contiguous l21) of D.SReal64 v => v | _ => RealVector.fromList []
                          fun wrL21 r = if r >= rem then () else
                            let fun wc c = if c >= jb then () else
                                  let val sp = 2 * (r * jb + c)
                                  in setZ (jEnd + r, j + c, {re = RealVector.sub (l21Vec, sp), im = RealVector.sub (l21Vec, sp + 1)}); wc (c + 1) end
                            in wc 0; wrL21 (r + 1) end
                          val () = wrL21 0
                          val a22 = I.slice (wTensor, [rRest, rRest])
                          val a22Upd = Blas.herk {uplo = Blas.Lower, trans = Blas.NoTrans, alpha = ~1.0, a = l21, beta = 1.0, c = SOME a22}
                          val a22Vec = case I.store (I.contiguous a22Upd) of D.SReal64 v => v | _ => RealVector.fromList []
                          fun wrA22 r = if r >= rem then () else
                            let fun wc c = if c > r then () else
                                  let val sp = 2 * (r * rem + c)
                                  in setZ (jEnd + r, jEnd + c, {re = RealVector.sub (a22Vec, sp), im = RealVector.sub (a22Vec, sp + 1)}); wc (c + 1) end
                            in wc 0; wrA22 (r + 1) end
                        in wrA22 0 end
                    | Upper =>
                        let
                          val u11 = I.slice (wTensor, [rJ, rJ])
                          val a12 = I.slice (wTensor, [rJ, rRest])
                          val u12 = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.ConjTrans, diag = Blas.NonUnit, alpha = cOne ()} (u11, a12)
                          val u12Vec = case I.store (I.contiguous u12) of D.SReal64 v => v | _ => RealVector.fromList []
                          fun wrU12 r = if r >= jb then () else
                            let fun wc c = if c >= rem then () else
                                  let val sp = 2 * (r * rem + c)
                                  in setZ (j + r, jEnd + c, {re = RealVector.sub (u12Vec, sp), im = RealVector.sub (u12Vec, sp + 1)}); wc (c + 1) end
                            in wc 0; wrU12 (r + 1) end
                          val () = wrU12 0
                          val a22 = I.slice (wTensor, [rRest, rRest])
                          val a22Upd = Blas.herk {uplo = Blas.Upper, trans = Blas.ConjTrans, alpha = ~1.0, a = u12, beta = 1.0, c = SOME a22}
                          val a22Vec = case I.store (I.contiguous a22Upd) of D.SReal64 v => v | _ => RealVector.fromList []
                          fun wrA22 r = if r >= rem then () else
                            let fun wc c = if c >= rem then () else
                                  (if c >= r then
                                     let val sp = 2 * (r * rem + c)
                                     in setZ (jEnd + r, jEnd + c, {re = RealVector.sub (a22Vec, sp), im = RealVector.sub (a22Vec, sp + 1)}) end
                                   else ();
                                   wc (c + 1))
                            in wc 0; wrA22 (r + 1) end
                        in wrA22 0 end
                  end
                else ();
                blockLoop jEnd
              end
          val () = blockLoop 0
        in
          I.makeRaw {dtype = TensorDtype.c128, shape = [n, n], strides = [n, 1],
                     offset = 0, size = n * n, cap = n * n, store = D.SReal64 (RealArray.vector work)}
        end
    end

  (* ---- Bunch-Kaufman LDL^H (sytrf/hetrf) ---- *)

  val bkAlpha : real = (1.0 + Math.sqrt 17.0) / 8.0

  fun ldltLower2DC128 (isHerm : bool, a : Tensor.c128)
    : {l : Tensor.c128, d : Tensor.c128, perm : Tensor.i64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "ldlt: matrix must be square") else ()
    in
      if n = 0 then
        {l = Tensor.zeros TensorDtype.c128 [0, 0],
         d = Tensor.zeros TensorDtype.c128 [0, 0],
         perm = Tensor.zeros TensorDtype.i64 [0]}
      else
        let
          val av = case I.store (I.contiguous a) of D.SReal64 v => v | _ => RealVector.fromList []
          val work = RealArray.array (2 * n * n, 0.0)
          val () = RealArray.copyVec {src = av, dst = work, di = 0}
          val lArr = RealArray.array (2 * n * n, 0.0)
          val dArr = RealArray.array (2 * n * n, 0.0)
          val perm = Array.tabulate (n, fn i => i)

          fun getZ (arr, r, c) =
            let val p = 2 * (r * n + c) in {re = RealArray.sub (arr, p), im = RealArray.sub (arr, p + 1)} end
          fun setZ (arr, r, c, {re, im} : TensorDtype.complex128) =
            let val p = 2 * (r * n + c) in RealArray.update (arr, p, re); RealArray.update (arr, p + 1, im) end
          fun adj (z : TensorDtype.complex128) = if isHerm then cConj z else z

          (* Symmetrize lower -> upper in `work` up front, zero imag on Herm diag *)
          val () =
            let
              fun si i = if i >= n then () else
                let
                  val () = if isHerm then setZ (work, i, i, {re = #re (getZ (work, i, i)), im = 0.0}) else ()
                  val () = setZ (lArr, i, i, cOne ())
                  fun sj j = if j >= i then () else
                    (setZ (work, j, i, adj (getZ (work, i, j))); sj (j + 1))
                in sj 0; si (i + 1) end
            in si 0 end

          fun symSwap (i, j, kDone) =
            if i = j then ()
            else
              let
                val t = Array.sub (perm, i)
                val () = Array.update (perm, i, Array.sub (perm, j))
                val () = Array.update (perm, j, t)
                (* Swap rows i and j in work across all cols, then cols i and j in work across all rows *)
                fun swRow c = if c >= n then () else
                  let val z = getZ (work, i, c) in setZ (work, i, c, getZ (work, j, c)); setZ (work, j, c, z); swRow (c + 1) end
                fun swCol r = if r >= n then () else
                  let val z = getZ (work, r, i) in setZ (work, r, i, getZ (work, r, j)); setZ (work, r, j, z); swCol (r + 1) end
                fun swL c = if c >= kDone then () else
                  let val z = getZ (lArr, i, c) in setZ (lArr, i, c, getZ (lArr, j, c)); setZ (lArr, j, c, z); swL (c + 1) end
              in
                swRow 0; swCol 0; swL 0
              end

          fun step k =
            if k >= n then ()
            else if k = n - 1 then
              (setZ (dArr, k, k, getZ (work, k, k)); ())
            else
              let
                val absAkk = cAbs (getZ (work, k, k))
                fun findColMax (r, bestR, bestV) =
                  if r >= n then (bestR, bestV)
                  else
                    let val v = cAbs (getZ (work, r, k))
                    in if v > bestV then findColMax (r + 1, r, v) else findColMax (r + 1, bestR, bestV) end
                val (rMax, colMax) = findColMax (k + 1, k + 1, 0.0)
                val (kstep, kp) =
                  if Real.== (colMax, 0.0) then (1, k)
                  else if absAkk >= bkAlpha * colMax then (1, k)
                  else
                    let
                      fun findRowMax (j, bestV) =
                        if j >= n then bestV
                        else if j = rMax then findRowMax (j + 1, bestV)
                        else findRowMax (j + 1, Real.max (bestV, cAbs (getZ (work, rMax, j))))
                      val rowMax = findRowMax (k, 0.0)
                    in
                      if absAkk * (rowMax / colMax) >= bkAlpha * colMax then (1, k)
                      else if cAbs (getZ (work, rMax, rMax)) >= bkAlpha * rowMax then (1, rMax)
                      else (2, rMax)
                    end
              in
                if kstep = 1 then
                  let
                    val () = symSwap (k, kp, k)
                    val dkk = getZ (work, k, k)
                    val () = setZ (dArr, k, k, dkk)
                    val () =
                      if not (cIsZero dkk) then
                        let
                          fun setL i = if i >= n then () else
                            (setZ (lArr, i, k, cDiv (getZ (work, i, k), dkk)); setL (i + 1))
                          val () = setL (k + 1)
                          fun updI i = if i >= n then () else
                            let
                              val lik = getZ (lArr, i, k)
                              fun updJ j = if j > i then () else
                                let val ajk = adj (getZ (work, j, k))
                                    val newV = cSub (getZ (work, i, j), cMul (lik, ajk))
                                in setZ (work, i, j, newV); setZ (work, j, i, adj newV); updJ (j + 1) end
                            in updJ (k + 1); updI (i + 1) end
                        in updI (k + 1) end
                      else ()
                  in
                    step (k + 1)
                  end
                else
                  let
                    val () = symSwap (k + 1, kp, k)
                    val d00 = getZ (work, k, k)
                    val d10 = getZ (work, k + 1, k)
                    val d01 = adj d10
                    val d11 = getZ (work, k + 1, k + 1)
                    val () = setZ (dArr, k, k, d00)
                    val () = setZ (dArr, k + 1, k, d10)
                    val () = setZ (dArr, k, k + 1, d01)
                    val () = setZ (dArr, k + 1, k + 1, d11)
                    (* Scale 2x2 pivot by its max entry to prevent overflow/underflow in det2 *)
                    val pivScale = Real.max (cAbs d00, Real.max (cAbs d10, cAbs d11))
                    fun cScaleInv (z : TensorDtype.complex128, s : real) =
                      {re = #re z / s, im = #im z / s}
                    val () =
                      if pivScale > 0.0 then
                        let
                          val sd00 = cScaleInv (d00, pivScale)
                          val sd01 = cScaleInv (d01, pivScale)
                          val sd10 = cScaleInv (d10, pivScale)
                          val sd11 = cScaleInv (d11, pivScale)
                          val sdet = cSub (cMul (sd00, sd11), cMul (sd01, sd10))
                        in
                          if not (cIsZero sdet) then
                            let
                              fun setL i = if i >= n then () else
                                let
                                  val a0 = cScaleInv (getZ (work, i, k), pivScale)
                                  val a1 = cScaleInv (getZ (work, i, k + 1), pivScale)
                                  val num0 = cSub (cMul (a0, sd11), cMul (a1, sd10))
                                  val num1 = cSub (cMul (a1, sd00), cMul (a0, sd01))
                                  val l0 = cDiv (num0, sdet)
                                  val l1 = cDiv (num1, sdet)
                                in
                                  setZ (lArr, i, k, l0);
                                  setZ (lArr, i, k + 1, l1);
                                  setL (i + 1)
                                end
                              val () = setL (k + 2)
                              fun updI i = if i >= n then () else
                                let
                                  val li0 = getZ (lArr, i, k)
                                  val li1 = getZ (lArr, i, k + 1)
                                  fun updJ j = if j > i then () else
                                    let
                                      val aj0 = adj (getZ (work, j, k))
                                      val aj1 = adj (getZ (work, j, k + 1))
                                      val subT = cAdd (cMul (li0, aj0), cMul (li1, aj1))
                                      val newV = cSub (getZ (work, i, j), subT)
                                    in
                                      setZ (work, i, j, newV);
                                      setZ (work, j, i, adj newV);
                                      updJ (j + 1)
                                    end
                                in updJ (k + 2); updI (i + 1) end
                            in updI (k + 2) end
                          else ()
                        end
                      else ()
                  in
                    step (k + 2)
                  end
              end
          val () = step 0
          val pTensor = I.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i => Int64.fromInt (Array.sub (perm, i))))
        in
          {l = I.makeRaw {dtype = TensorDtype.c128, shape = [n, n], strides = [n, 1], offset = 0, size = n * n, cap = n * n, store = D.SReal64 (RealArray.vector lArr)},
           d = I.makeRaw {dtype = TensorDtype.c128, shape = [n, n], strides = [n, 1], offset = 0, size = n * n, cap = n * n, store = D.SReal64 (RealArray.vector dArr)},
           perm = pTensor}
        end
    end

  fun ldlt2DC128 (isHerm : bool, up : uplo, a : Tensor.c128)
    : {l : Tensor.c128, d : Tensor.c128, perm : Tensor.i64} =
    case up of
      Lower => ldltLower2DC128 (isHerm, a)
    | Upper =>
        let
          val n = I.dim (a, 0)
          val aRev = Tensor.flip (a, [0, 1])
          val {l = lr, d = dr, perm = pr} = ldltLower2DC128 (isHerm, aRev)
          val l = Tensor.contiguous (Tensor.flip (lr, [0, 1]))
          val d = Tensor.contiguous (Tensor.flip (dr, [0, 1]))
          val pv = I.toVector pr
          val perm = I.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i =>
            Int64.fromInt (n - 1 - Int64.toInt (Vector.sub (pv, n - 1 - i)))))
        in
          {l = l, d = d, perm = perm}
        end

  (* ---- Householder WY QR, Pivoted QR (geqp3), LQ, RQ ---- *)

  val qrBlock : int = 32

  fun qr2DF64 (mode : qr_mode, a : Tensor.f64) : {q : Tensor.f64, r : Tensor.f64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val k = Int.min (m, n)
      val bk = !activeBackend
    in
      case (Int.min (m, n) >= #minDim bk, #dgeqrf bk) of
        (true, SOME cb) => cb (mode, a)
      | _ =>
          if m = 0 orelse n = 0 then
            let
              val rShp = case mode of QrComplete => [m, n] | _ => [k, n]
              val q = case mode of QrROnly => Tensor.zeros TensorDtype.f64 [0, 0]
                                 | QrComplete => Tensor.identity TensorDtype.f64 m
                                 | QrReduced => I.slice (Tensor.identity TensorDtype.f64 m, [I.All, I.Range {start = SOME 0, stop = SOME k, step = SOME 1}])
            in
              {q = q, r = Tensor.zeros TensorDtype.f64 rShp}
            end
          else
            let
              val av = I.toRealVector a
              val work = RealArray.array (m * n, 0.0)
              val () = RealArray.copyVec {src = av, dst = work, di = 0}
              val taus = RealArray.array (k, 0.0)

              (* Householder vector generation (LAPACK larfg style) *)
              fun panelQR (j : int, jb : int) : RealArray.array =
                let
                  val tMat = RealArray.array (jb * jb, 0.0)
                  val jEnd = j + jb
                  fun colStep col =
                    if col >= jEnd then ()
                    else
                      let
                        val x0 = RealArray.sub (work, col * n + col)
                        (* Overflow-safe 2-norm of work[col..m-1, col] *)
                        fun maxAbs (r, mx) =
                          if r >= m then mx
                          else maxAbs (r + 1, Real.max (mx, Real.abs (RealArray.sub (work, r * n + col))))
                        val mx = maxAbs (col, 0.0)
                        fun tailZero r =
                          if r >= m then true
                          else Real.== (RealArray.sub (work, r * n + col), 0.0) andalso tailZero (r + 1)
                      in
                        if tailZero (col + 1) orelse Real.== (mx, 0.0) then
                          RealArray.update (taus, col, 0.0)
                        else
                          let
                            fun sumSq (r, acc) =
                              if r >= m then acc
                              else let val s = RealArray.sub (work, r * n + col) / mx in sumSq (r + 1, acc + s * s) end
                            val sNorm = Math.sqrt (sumSq (col, 0.0))
                            val sx0 = x0 / mx
                            val sBeta = if sx0 >= 0.0 then ~sNorm else sNorm
                            val beta = mx * sBeta
                            val tau = (sBeta - sx0) / sBeta
                            val sScale = sx0 - sBeta
                            val () = RealArray.update (taus, col, tau)
                            val () = RealArray.update (work, col * n + col, beta)
                            fun normV r =
                              if r >= m then ()
                              else (RealArray.update (work, r * n + col, (RealArray.sub (work, r * n + col) / mx) / sScale);
                                    normV (r + 1))
                            val () = normV (col + 1)
                            (* Apply H_col = I - tau * v * v^T to remaining cols in panel [col+1 .. jEnd-1] *)
                            fun applyC c =
                              if c >= jEnd then ()
                              else
                                let
                                  fun dotV (r, acc) =
                                    if r >= m then acc
                                    else dotV (r + 1, acc + RealArray.sub (work, r * n + col) * RealArray.sub (work, r * n + c))
                                  val s = tau * (RealArray.sub (work, col * n + c) + dotV (col + 1, 0.0))
                                  val () = RealArray.update (work, col * n + c, RealArray.sub (work, col * n + c) - s)
                                  fun subV r =
                                    if r >= m then ()
                                    else (RealArray.update (work, r * n + c,
                                            RealArray.sub (work, r * n + c) - s * RealArray.sub (work, r * n + col));
                                          subV (r + 1))
                                in subV (col + 1); applyC (c + 1) end
                          in
                            applyC (col + 1)
                          end;
                        colStep (col + 1)
                      end
                  val () = colStep j
                  (* Build upper-triangular WY factor T (jb x jb) via larft *)
                  fun buildT idx =
                    if idx >= jb then ()
                    else
                      let
                        val col = j + idx
                        val tau = RealArray.sub (taus, col)
                      in
                        if Real.== (tau, 0.0) then ()
                        else
                          let
                            val () = RealArray.update (tMat, idx * jb + idx, tau)
                            (* T[0..idx-1, idx] = -tau * T[0..idx-1, 0..idx-1] * (V[:, 0..idx-1]^T * v_idx) *)
                            val wCol = Array.array (idx, 0.0)
                            fun compW c0 =
                              if c0 >= idx then ()
                              else
                                let
                                  val vc = j + c0
                                  (* Note v_idx[col] = 1, v_idx[r < col] = 0 *)
                                  val initDot = RealArray.sub (work, col * n + vc)
                                  fun dLoop (r, acc) =
                                    if r >= m then acc
                                    else dLoop (r + 1, acc + RealArray.sub (work, r * n + vc) * RealArray.sub (work, r * n + col))
                                in Array.update (wCol, c0, ~tau * dLoop (col + 1, initDot)); compW (c0 + 1) end
                            val () = compW 0
                            fun mulT r0 =
                              if r0 >= idx then ()
                              else
                                let
                                  fun sumT (c0, acc) =
                                    if c0 >= idx then acc
                                    else sumT (c0 + 1, acc + RealArray.sub (tMat, r0 * jb + c0) * Array.sub (wCol, c0))
                                in RealArray.update (tMat, r0 * jb + idx, sumT (r0, 0.0)); mulT (r0 + 1) end
                          in mulT 0 end;
                        buildT (idx + 1)
                      end
                  val () = buildT 0
                in
                  tMat
                end

              (* Extract V of size (m - j) x jb from work[j:m, j:j+jb] *)
              fun extractV (j, jb) =
                let
                  val rows = m - j
                  val vArr = RealArray.array (rows * jb, 0.0)
                  fun loopR r =
                    if r >= rows then ()
                    else
                      let fun loopC c =
                            if c >= jb then ()
                            else
                              (if r = c then RealArray.update (vArr, r * jb + c, 1.0)
                               else if r > c then RealArray.update (vArr, r * jb + c, RealArray.sub (work, (j + r) * n + (j + c)))
                               else ();
                               loopC (c + 1))
                      in loopC 0; loopR (r + 1) end
                  val () = loopR 0
                in
                  I.fromRealVector ([rows, jb], RealArray.vector vArr)
                end

              val blocks = ref ([] : (int * int * Tensor.f64 * Tensor.f64) list)
              fun blockLoop j =
                if j >= k then ()
                else
                  let
                    val jb = Int.min (qrBlock, k - j)
                    val tMat = panelQR (j, jb)
                    val tTen = I.fromRealVector ([jb, jb], RealArray.vector tMat)
                    val vTen = extractV (j, jb)
                    val () = blocks := (j, jb, vTen, tTen) :: !blocks
                    val jEnd = j + jb
                  in
                    if jEnd < n then
                      let
                        (* A[j:m, jEnd:n] -= V * (T^T * (V^T * A[j:m, jEnd:n])) *)
                        val aSub = Tensor.tabulate TensorDtype.f64 ([m - j, n - jEnd],
                          fn [r, c] => RealArray.sub (work, (j + r) * n + (jEnd + c)) | _ => 0.0)
                        val vtA = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = vTen, b = aSub, beta = 0.0, c = NONE}
                        val tvtA = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = tTen, b = vtA, beta = 0.0, c = NONE}
                        val aUpd = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = ~1.0, a = vTen, b = tvtA, beta = 1.0, c = SOME aSub}
                        val uVec = I.toRealVector aUpd
                        val colsRest = n - jEnd
                        fun wr r = if r >= m - j then () else
                          let fun wc c = if c >= colsRest then () else
                                (RealArray.update (work, (j + r) * n + (jEnd + c), RealVector.sub (uVec, r * colsRest + c)); wc (c + 1))
                          in wc 0; wr (r + 1) end
                      in wr 0 end
                    else ();
                    blockLoop jEnd
                  end
              val () = blockLoop 0

              val rRows = case mode of QrComplete => m | _ => k
              val rArr = RealArray.array (rRows * n, 0.0)
              fun fillR i =
                if i >= rRows then ()
                else
                  let fun col j = if j >= n then () else
                        (if i <= j then RealArray.update (rArr, i * n + j, RealArray.sub (work, i * n + j)) else ();
                         col (j + 1))
                  in col 0; fillR (i + 1) end
              val () = fillR 0
              val rTen = I.fromRealVector ([rRows, n], RealArray.vector rArr)
              val qTen =
                case mode of
                  QrROnly => Tensor.zeros TensorDtype.f64 [0, 0]
                | _ =>
                    let
                      val qCols = case mode of QrComplete => m | _ => k
                      val qInit = I.slice (Tensor.identity TensorDtype.f64 m,
                        [I.All, I.Range {start = SOME 0, stop = SOME qCols, step = SOME 1}])
                      (* Apply blocks in reverse order: Q[j:m, j:qCols] -= V * (T * (V^T * Q[j:m, j:qCols])) *)
                      fun applyRev (qCur, []) = qCur
                        | applyRev (qCur, (j, _, vTen, tTen) :: more) =
                            let
                              val qSub = I.slice (qCur, [I.Range {start = SOME j, stop = NONE, step = SOME 1},
                                                         I.Range {start = SOME j, stop = NONE, step = SOME 1}])
                              val vtQ = Blas.gemm {transA = Blas.Trans, transB = Blas.NoTrans, alpha = 1.0, a = vTen, b = qSub, beta = 0.0, c = NONE}
                              val tvtQ = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = 1.0, a = tTen, b = vtQ, beta = 0.0, c = NONE}
                              val qSubUpd = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = ~1.0, a = vTen, b = tvtQ, beta = 1.0, c = SOME qSub}
                              val qM = I.mutThaw qCur
                              val qView = I.mutSliceView (qM, [I.Range {start = SOME j, stop = NONE, step = SOME 1},
                                                               I.Range {start = SOME j, stop = NONE, step = SOME 1}])
                              val () = I.mutCopyInto {src = qSubUpd, dst = qView}
                            in
                              applyRev (I.mutFreeze qM, more)
                            end
                    in
                      applyRev (qInit, !blocks)
                    end
            in
              {q = qTen, r = rTen}
            end
    end

  fun qr2DC128 (mode : qr_mode, a : Tensor.c128) : {q : Tensor.c128, r : Tensor.c128} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val k = Int.min (m, n)
    in
      if m = 0 orelse n = 0 then
        let
          val rShp = case mode of QrComplete => [m, n] | _ => [k, n]
          val q = case mode of QrROnly => Tensor.zeros TensorDtype.c128 [0, 0]
                             | QrComplete => Tensor.identity TensorDtype.c128 m
                             | QrReduced => I.slice (Tensor.identity TensorDtype.c128 m, [I.All, I.Range {start = SOME 0, stop = SOME k, step = SOME 1}])
        in {q = q, r = Tensor.zeros TensorDtype.c128 rShp} end
      else
        let
          val av = case I.store (I.contiguous a) of D.SReal64 v => v | _ => RealVector.fromList []
          val work = RealArray.array (2 * m * n, 0.0)
          val () = RealArray.copyVec {src = av, dst = work, di = 0}
          fun getZ (r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (work, p), im = RealArray.sub (work, p + 1)} end
          fun setZ (r, c, {re, im} : TensorDtype.complex128) =
            let val p = 2 * (r * n + c) in RealArray.update (work, p, re); RealArray.update (work, p + 1, im) end
          val taus = Array.array (k, cZero ())

          fun panelQR (j, jb) =
            let
              val tArr = RealArray.array (2 * jb * jb, 0.0)
              fun setT (r, c, {re, im} : TensorDtype.complex128) =
                let val p = 2 * (r * jb + c) in RealArray.update (tArr, p, re); RealArray.update (tArr, p + 1, im) end
              fun getT (r, c) = let val p = 2 * (r * jb + c) in {re = RealArray.sub (tArr, p), im = RealArray.sub (tArr, p + 1)} end
              val jEnd = j + jb
              fun colStep col =
                if col >= jEnd then ()
                else
                  let
                    val x0 = getZ (col, col)
                    fun maxAbs (r, mx) = if r >= m then mx else maxAbs (r + 1, Real.max (mx, cAbs (getZ (r, col))))
                    val mx = maxAbs (col, 0.0)
                    fun tailZero r = if r >= m then true else cIsZero (getZ (r, col)) andalso tailZero (r + 1)
                  in
                    if (tailZero (col + 1) andalso Real.== (#im x0, 0.0)) orelse Real.== (mx, 0.0) then
                      Array.update (taus, col, cZero ())
                    else
                      let
                        fun sumSq (r, acc) =
                          if r >= m then acc
                          else let val {re, im} = getZ (r, col)
                                   val rr = re / mx val ii = im / mx
                               in sumSq (r + 1, acc + rr * rr + ii * ii) end
                        val sNorm = Math.sqrt (sumSq (col, 0.0))
                        val sx0 = {re = #re x0 / mx, im = #im x0 / mx}
                        val asx0 = cAbs sx0
                        val sBeta =
                          if Real.== (asx0, 0.0) then {re = ~sNorm, im = 0.0}
                          else {re = ~(#re sx0 / asx0) * sNorm, im = ~(#im sx0 / asx0) * sNorm}
                        val beta = {re = mx * #re sBeta, im = mx * #im sBeta}
                        val tau = cDiv (cSub (sBeta, sx0), sBeta)
                        val sScale = cSub (sx0, sBeta)
                        val () = Array.update (taus, col, tau)
                        val () = setZ (col, col, beta)
                        fun normV r =
                          if r >= m then ()
                          else
                            let val {re, im} = getZ (r, col)
                            in setZ (r, col, cDiv ({re = re / mx, im = im / mx}, sScale)); normV (r + 1) end
                        val () = normV (col + 1)
                        (* Apply H = I - conj(tau) * v * v^H from left: column c <- column c - conj(tau) * v * (v^H * column c) *)
                        val tauC = cConj tau
                        fun applyC c =
                          if c >= jEnd then ()
                          else
                            let
                              fun dotV (r, acc) =
                                if r >= m then acc
                                else dotV (r + 1, cAdd (acc, cMul (cConj (getZ (r, col)), getZ (r, c))))
                              val s = cMul (tauC, dotV (col + 1, getZ (col, c)))
                              val () = setZ (col, c, cSub (getZ (col, c), s))
                              fun subV r =
                                if r >= m then ()
                                else (setZ (r, c, cSub (getZ (r, c), cMul (s, getZ (r, col)))); subV (r + 1))
                            in subV (col + 1); applyC (c + 1) end
                      in applyC (col + 1) end;
                    colStep (col + 1)
                  end
              val () = colStep j
              (* Build T (jb x jb): Q_block = I - V * T * V^H *)
              fun buildT idx =
                if idx >= jb then ()
                else
                  let
                    val col = j + idx
                    val tau = Array.sub (taus, col)
                  in
                    if cIsZero tau then ()
                    else
                      let
                        val () = setT (idx, idx, tau)
                        val wCol = Array.array (idx, cZero ())
                        fun compW c0 =
                          if c0 >= idx then ()
                          else
                            let
                              val vc = j + c0
                              val initDot = cConj (getZ (col, vc))
                              fun dLoop (r, acc) =
                                if r >= m then acc
                                else dLoop (r + 1, cAdd (acc, cMul (cConj (getZ (r, vc)), getZ (r, col))))
                            in Array.update (wCol, c0, cMul (cNeg tau, dLoop (col + 1, initDot))); compW (c0 + 1) end
                        val () = compW 0
                        fun mulT r0 =
                          if r0 >= idx then ()
                          else
                            let
                              fun sumT (c0, acc) =
                                if c0 >= idx then acc
                                else sumT (c0 + 1, cAdd (acc, cMul (getT (r0, c0), Array.sub (wCol, c0))))
                            in setT (r0, idx, sumT (r0, cZero ())); mulT (r0 + 1) end
                      in mulT 0 end;
                    buildT (idx + 1)
                  end
              val () = buildT 0
            in
              tArr
            end

          fun extractV (j, jb) =
            let
              val rows = m - j
              val vArr = RealArray.array (2 * rows * jb, 0.0)
              fun loopR r =
                if r >= rows then ()
                else
                  let fun loopC c = if c >= jb then () else
                        let val dp = 2 * (r * jb + c)
                        in if r = c then RealArray.update (vArr, dp, 1.0)
                           else if r > c then
                             let val {re, im} = getZ (j + r, j + c)
                             in RealArray.update (vArr, dp, re); RealArray.update (vArr, dp + 1, im) end
                           else ();
                           loopC (c + 1) end
                  in loopC 0; loopR (r + 1) end
              val () = loopR 0
            in
              I.makeRaw {dtype = TensorDtype.c128, shape = [rows, jb], strides = [jb, 1],
                         offset = 0, size = rows * jb, cap = rows * jb, store = D.SReal64 (RealArray.vector vArr)}
            end

          val blocks = ref ([] : (int * int * Tensor.c128 * Tensor.c128) list)
          fun blockLoop j =
            if j >= k then ()
            else
              let
                val jb = Int.min (qrBlock, k - j)
                val tArr = panelQR (j, jb)
                val tTen = I.makeRaw {dtype = TensorDtype.c128, shape = [jb, jb], strides = [jb, 1],
                                      offset = 0, size = jb * jb, cap = jb * jb, store = D.SReal64 (RealArray.vector tArr)}
                val vTen = extractV (j, jb)
                val () = blocks := (j, jb, vTen, tTen) :: !blocks
                val jEnd = j + jb
              in
                if jEnd < n then
                  let
                    val aSub = Tensor.tabulate TensorDtype.c128 ([m - j, n - jEnd],
                      fn [r, c] => getZ (j + r, jEnd + c) | _ => cZero ())
                    val vhA = Blas.gemm {transA = Blas.ConjTrans, transB = Blas.NoTrans, alpha = cOne (), a = vTen, b = aSub, beta = cZero (), c = NONE}
                    val thvhA = Blas.gemm {transA = Blas.ConjTrans, transB = Blas.NoTrans, alpha = cOne (), a = tTen, b = vhA, beta = cZero (), c = NONE}
                    val aUpd = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = {re = ~1.0, im = 0.0}, a = vTen, b = thvhA, beta = cOne (), c = SOME aSub}
                    val uVec = case I.store (I.contiguous aUpd) of D.SReal64 v => v | _ => RealVector.fromList []
                    val colsRest = n - jEnd
                    fun wr r = if r >= m - j then () else
                      let fun wc c = if c >= colsRest then () else
                            let val sp = 2 * (r * colsRest + c)
                            in setZ (j + r, jEnd + c, {re = RealVector.sub (uVec, sp), im = RealVector.sub (uVec, sp + 1)}); wc (c + 1) end
                      in wc 0; wr (r + 1) end
                  in wr 0 end
                else ();
                blockLoop jEnd
              end
          val () = blockLoop 0

          val rRows = case mode of QrComplete => m | _ => k
          val rArr = RealArray.array (2 * rRows * n, 0.0)
          fun fillR i =
            if i >= rRows then ()
            else
              let fun col j = if j >= n then () else
                    (if i <= j then
                       let val {re, im} = getZ (i, j)
                           val dp = 2 * (i * n + j)
                       in RealArray.update (rArr, dp, re); RealArray.update (rArr, dp + 1, im) end
                     else ();
                     col (j + 1))
              in col 0; fillR (i + 1) end
          val () = fillR 0
          val rTen = I.makeRaw {dtype = TensorDtype.c128, shape = [rRows, n], strides = [n, 1],
                                offset = 0, size = rRows * n, cap = rRows * n, store = D.SReal64 (RealArray.vector rArr)}
          val qTen =
            case mode of
              QrROnly => Tensor.zeros TensorDtype.c128 [0, 0]
            | _ =>
                let
                  val qCols = case mode of QrComplete => m | _ => k
                  val qInit = I.slice (Tensor.identity TensorDtype.c128 m,
                    [I.All, I.Range {start = SOME 0, stop = SOME qCols, step = SOME 1}])
                  fun applyRev (qCur, []) = qCur
                    | applyRev (qCur, (j, _, vTen, tTen) :: more) =
                        let
                          val qSub = I.slice (qCur, [I.Range {start = SOME j, stop = NONE, step = SOME 1},
                                                     I.Range {start = SOME j, stop = NONE, step = SOME 1}])
                          val vhQ = Blas.gemm {transA = Blas.ConjTrans, transB = Blas.NoTrans, alpha = cOne (), a = vTen, b = qSub, beta = cZero (), c = NONE}
                          val tvhQ = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = cOne (), a = tTen, b = vhQ, beta = cZero (), c = NONE}
                          val qSubUpd = Blas.gemm {transA = Blas.NoTrans, transB = Blas.NoTrans, alpha = {re = ~1.0, im = 0.0}, a = vTen, b = tvhQ, beta = cOne (), c = SOME qSub}
                          val qM = I.mutThaw qCur
                          val qView = I.mutSliceView (qM, [I.Range {start = SOME j, stop = NONE, step = SOME 1},
                                                           I.Range {start = SOME j, stop = NONE, step = SOME 1}])
                          val () = I.mutCopyInto {src = qSubUpd, dst = qView}
                        in
                          applyRev (I.mutFreeze qM, more)
                        end
                in
                  applyRev (qInit, !blocks)
                end
        in
          {q = qTen, r = rTen}
        end
    end

  (* Column-pivoted QR (geqp3 Businger-Golub with cancellation guard) *)
  fun qrPivoted2DC128 (isC : bool, mode : qr_mode, a : Tensor.c128)
    : {q : Tensor.c128, r : Tensor.c128, perm : Tensor.i64} =
    let
      val (m, n) = case I.shape a of [r, c] => (r, c) | _ => (0, 0)
      val k = Int.min (m, n)
    in
      if m = 0 orelse n = 0 then
        let
          val rShp = case mode of QrComplete => [m, n] | _ => [k, n]
          val q = case mode of QrROnly => Tensor.zeros TensorDtype.c128 [0, 0]
                             | QrComplete => Tensor.identity TensorDtype.c128 m
                             | QrReduced => I.slice (Tensor.identity TensorDtype.c128 m, [I.All, I.Range {start = SOME 0, stop = SOME k, step = SOME 1}])
        in {q = q, r = Tensor.zeros TensorDtype.c128 rShp, perm = Tensor.arangeInt {start = 0, stop = n, step = 1}} end
      else
        let
          val av = case I.store (I.contiguous a) of D.SReal64 v => v | _ => RealVector.fromList []
          val work = RealArray.array (2 * m * n, 0.0)
          val () = RealArray.copyVec {src = av, dst = work, di = 0}
          fun getZ (r, c) = let val p = 2 * (r * n + c) in {re = RealArray.sub (work, p), im = RealArray.sub (work, p + 1)} end
          fun setZ (r, c, {re, im} : TensorDtype.complex128) =
            let val p = 2 * (r * n + c) in RealArray.update (work, p, re); RealArray.update (work, p + 1, im) end
          val perm = Array.tabulate (n, fn i => i)
          val taus = Array.array (k, cZero ())
          fun colNorm (startRow, c) =
            let
              fun mxL (r, mx) = if r >= m then mx else mxL (r + 1, Real.max (mx, cAbs (getZ (r, c))))
              val mx = mxL (startRow, 0.0)
            in
              if Real.== (mx, 0.0) then 0.0
              else
                let fun ss (r, acc) = if r >= m then acc else
                      let val {re, im} = getZ (r, c) val rr = re / mx val ii = im / mx
                      in ss (r + 1, acc + rr * rr + ii * ii) end
                in mx * Math.sqrt (ss (startRow, 0.0)) end
            end
          val vn = RealArray.tabulate (n, fn c => colNorm (0, c))
          val origVn = RealArray.tabulate (n, fn c => RealArray.sub (vn, c))
          val tol3z = Math.sqrt machEps

          fun swapCols (c1, c2) =
            if c1 = c2 then ()
            else
              let
                val t = Array.sub (perm, c1)
                val () = Array.update (perm, c1, Array.sub (perm, c2))
                val () = Array.update (perm, c2, t)
                val nv = RealArray.sub (vn, c1)
                val () = RealArray.update (vn, c1, RealArray.sub (vn, c2))
                val () = RealArray.update (vn, c2, nv)
                val ov = RealArray.sub (origVn, c1)
                val () = RealArray.update (origVn, c1, RealArray.sub (origVn, c2))
                val () = RealArray.update (origVn, c2, ov)
                fun sw r = if r >= m then () else
                  let val z = getZ (r, c1) in setZ (r, c1, getZ (r, c2)); setZ (r, c2, z); sw (r + 1) end
              in sw 0 end

          fun step i =
            if i >= k then ()
            else
              let
                fun findPiv (c, bestC, bestV) =
                  if c >= n then bestC
                  else let val v = RealArray.sub (vn, c)
                       in if v > bestV then findPiv (c + 1, c, v) else findPiv (c + 1, bestC, bestV) end
                val piv = findPiv (i + 1, i, RealArray.sub (vn, i))
                val () = swapCols (i, piv)
                val x0 = getZ (i, i)
                fun maxAbsCol (r, mx) = if r >= m then mx else maxAbsCol (r + 1, Real.max (mx, cAbs (getZ (r, i))))
                val mx = maxAbsCol (i, 0.0)
                fun tailZero r = if r >= m then true else cIsZero (getZ (r, i)) andalso tailZero (r + 1)
                val () =
                  if (tailZero (i + 1) andalso Real.== (#im x0, 0.0)) orelse Real.== (mx, 0.0) then
                    Array.update (taus, i, cZero ())
                  else
                    let
                      fun sumSq (r, acc) =
                        if r >= m then acc
                        else let val {re, im} = getZ (r, i)
                                 val rr = re / mx val ii = im / mx
                             in sumSq (r + 1, acc + rr * rr + ii * ii) end
                      val sNorm = Math.sqrt (sumSq (i, 0.0))
                      val sx0 = {re = #re x0 / mx, im = #im x0 / mx}
                      val asx0 = cAbs sx0
                      val sBeta =
                        if Real.== (asx0, 0.0) then {re = ~sNorm, im = 0.0}
                        else {re = ~(#re sx0 / asx0) * sNorm, im = ~(#im sx0 / asx0) * sNorm}
                      val beta = {re = mx * #re sBeta, im = mx * #im sBeta}
                      val tau = cDiv (cSub (sBeta, sx0), sBeta)
                      val sScale = cSub (sx0, sBeta)
                      val () = Array.update (taus, i, tau)
                      val () = setZ (i, i, beta)
                      fun normV r =
                        if r >= m then ()
                        else
                          let val {re, im} = getZ (r, i)
                          in setZ (r, i, cDiv ({re = re / mx, im = im / mx}, sScale)); normV (r + 1) end
                      val () = normV (i + 1)
                      val tauC = cConj tau
                      fun applyC c =
                        if c >= n then ()
                        else
                          let
                            fun dotV (r, acc) =
                              if r >= m then acc
                              else dotV (r + 1, cAdd (acc, cMul (cConj (getZ (r, i)), getZ (r, c))))
                            val s = cMul (tauC, dotV (i + 1, getZ (i, c)))
                            val () = setZ (i, c, cSub (getZ (i, c), s))
                            fun subV r = if r >= m then () else (setZ (r, c, cSub (getZ (r, c), cMul (s, getZ (r, i)))); subV (r + 1))
                            val () = subV (i + 1)
                            (* Downdate column norm with cancellation guard *)
                            val oldN = RealArray.sub (vn, c)
                            val () =
                              if oldN > 0.0 then
                                let
                                  val temp = cAbs (getZ (i, c)) / oldN
                                  val t1 = Real.max (0.0, 1.0 - temp * temp)
                                  val o0 = RealArray.sub (origVn, c)
                                  val temp2 = t1 * (oldN / o0) * (oldN / o0)
                                in
                                  if temp2 <= tol3z then RealArray.update (vn, c, colNorm (i + 1, c))
                                  else RealArray.update (vn, c, oldN * Math.sqrt t1)
                                end
                              else ()
                          in applyC (c + 1) end
                    in applyC (i + 1) end
              in
                step (i + 1)
              end
          val () = step 0
          val rRows = case mode of QrComplete => m | _ => k
          val rArr = RealArray.array (2 * rRows * n, 0.0)
          fun fillR i = if i >= rRows then () else
            let fun col j = if j >= n then () else
                  (if i <= j then
                     let val {re, im} = getZ (i, j) val dp = 2 * (i * n + j)
                     in RealArray.update (rArr, dp, re); RealArray.update (rArr, dp + 1, if isC then im else 0.0) end
                   else ();
                   col (j + 1))
            in col 0; fillR (i + 1) end
          val () = fillR 0
          val rTen = I.makeRaw {dtype = TensorDtype.c128, shape = [rRows, n], strides = [n, 1],
                                offset = 0, size = rRows * n, cap = rRows * n, store = D.SReal64 (RealArray.vector rArr)}
          val qTen =
            case mode of
              QrROnly => Tensor.zeros TensorDtype.c128 [0, 0]
            | _ =>
                let
                  val qCols = case mode of QrComplete => m | _ => k
                  val qArr = RealArray.array (2 * m * qCols, 0.0)
                  fun initQ i = if i >= qCols then () else (RealArray.update (qArr, 2 * (i * qCols + i), 1.0); initQ (i + 1))
                  val () = initQ 0
                  fun getQ (r, c) = let val p = 2 * (r * qCols + c) in {re = RealArray.sub (qArr, p), im = RealArray.sub (qArr, p + 1)} end
                  fun setQ (r, c, {re, im} : TensorDtype.complex128) =
                    let val p = 2 * (r * qCols + c) in RealArray.update (qArr, p, re); RealArray.update (qArr, p + 1, im) end
                  fun backLoop i =
                    if i < 0 then ()
                    else
                      let
                        val tau = Array.sub (taus, i)
                        val () =
                          if not (cIsZero tau) then
                            let
                              fun applyC c =
                                if c >= qCols then ()
                                else
                                  let
                                    fun dotV (r, acc) =
                                      if r >= m then acc
                                      else dotV (r + 1, cAdd (acc, cMul (cConj (getZ (r, i)), getQ (r, c))))
                                    val s = cMul (tau, dotV (i + 1, getQ (i, c)))
                                    val () = setQ (i, c, cSub (getQ (i, c), s))
                                    fun subV r = if r >= m then () else (setQ (r, c, cSub (getQ (r, c), cMul (s, getZ (r, i)))); subV (r + 1))
                                  in subV (i + 1); applyC (c + 1) end
                            in applyC i end
                          else ()
                      in backLoop (i - 1) end
                  val () = backLoop (k - 1)
                in
                  I.makeRaw {dtype = TensorDtype.c128, shape = [m, qCols], strides = [qCols, 1],
                             offset = 0, size = m * qCols, cap = m * qCols, store = D.SReal64 (RealArray.vector qArr)}
                end
          val permTen = I.fromVector TensorDtype.i64 ([n], Vector.tabulate (n, fn i => Int64.fromInt (Array.sub (perm, i))))
        in
          {q = qTen, r = rTen, perm = permTen}
        end
    end

  (* ---- Tridiagonal & Banded 2D Solvers ---- *)

  fun solveTridiag2DC128 (dl : Tensor.c128, d : Tensor.c128, du : Tensor.c128, rhs : Tensor.c128) : Tensor.c128 =
    let
      val n = I.dim (d, 0)
      val nrhs = I.dim (rhs, 1)
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, nrhs]
      else if n = 1 then
        let val d0 = Tensor.get (d, [0])
        in
          if cIsZero d0 then TensorError.fail (TensorError.SingularMatrix, "solveTridiagonal: zero pivot")
          else Tensor.tabulate TensorDtype.c128 ([1, nrhs], fn [_, j] => cDiv (Tensor.get (rhs, [0, j]), d0) | _ => cZero ())
        end
      else
        let
          val dlA = Array.tabulate (n - 1, fn i => Tensor.get (dl, [i]))
          val dA = Array.tabulate (n, fn i => Tensor.get (d, [i]))
          val duA = Array.tabulate (n - 1, fn i => Tensor.get (du, [i]))
          val du2A = Array.array (n, cZero ())
          val bA = Array.tabulate (n * nrhs, fn idx => Tensor.get (rhs, [idx div nrhs, idx mod nrhs]))
          fun fwd i =
            if i >= n - 1 then ()
            else
              let
                val di = Array.sub (dA, i)
                val l = Array.sub (dlA, i)
              in
                if cAbs di >= cAbs l then
                  let
                    val () = if cIsZero di then TensorError.fail (TensorError.SingularMatrix, "solveTridiagonal: singular matrix") else ()
                    val fact = cDiv (l, di)
                    val () = Array.update (dA, i + 1, cSub (Array.sub (dA, i + 1), cMul (fact, Array.sub (duA, i))))
                    val () = if i + 1 < n - 1 then Array.update (du2A, i, cZero ()) else ()
                    fun updB c = if c >= nrhs then () else
                      let val v = cSub (Array.sub (bA, (i + 1) * nrhs + c), cMul (fact, Array.sub (bA, i * nrhs + c)))
                      in Array.update (bA, (i + 1) * nrhs + c, v); updB (c + 1) end
                  in updB 0 end
                else
                  let
                    val fact = cDiv (di, l)
                    val () = Array.update (dA, i, l)
                    val temp = Array.sub (duA, i)
                    val () = Array.update (duA, i, Array.sub (dA, i + 1))
                    val () = Array.update (dA, i + 1, cSub (temp, cMul (fact, Array.sub (duA, i))))
                    val () =
                      if i + 1 < n - 1 then
                        (Array.update (du2A, i, Array.sub (duA, i + 1));
                         Array.update (duA, i + 1, cNeg (cMul (fact, Array.sub (duA, i + 1)))))
                      else ()
                    fun swB c = if c >= nrhs then () else
                      let
                        val b0 = Array.sub (bA, i * nrhs + c)
                        val b1 = Array.sub (bA, (i + 1) * nrhs + c)
                      in
                        Array.update (bA, i * nrhs + c, b1);
                        Array.update (bA, (i + 1) * nrhs + c, cSub (b0, cMul (fact, b1)));
                        swB (c + 1)
                      end
                  in swB 0 end;
                fwd (i + 1)
              end
          val () = fwd 0
          val dn1 = Array.sub (dA, n - 1)
          val () = if cIsZero dn1 then TensorError.fail (TensorError.SingularMatrix, "solveTridiagonal: singular matrix") else ()
          fun bwdCol c =
            if c >= nrhs then ()
            else
              let
                val () = Array.update (bA, (n - 1) * nrhs + c, cDiv (Array.sub (bA, (n - 1) * nrhs + c), dn1))
                fun loop i =
                  if i < 0 then ()
                  else
                    let
                      val s1 = cMul (Array.sub (duA, i), Array.sub (bA, (i + 1) * nrhs + c))
                      val s2 = if i + 2 < n then cMul (Array.sub (du2A, i), Array.sub (bA, (i + 2) * nrhs + c)) else cZero ()
                      val num = cSub (Array.sub (bA, i * nrhs + c), cAdd (s1, s2))
                    in
                      Array.update (bA, i * nrhs + c, cDiv (num, Array.sub (dA, i)));
                      loop (i - 1)
                    end
              in loop (n - 2); bwdCol (c + 1) end
          val () = bwdCol 0
        in
          Tensor.tabulate TensorDtype.c128 ([n, nrhs], fn [i, j] => Array.sub (bA, i * nrhs + j) | _ => cZero ())
        end
    end

  fun solveSpdTridiag2DC128 (d : Tensor.c128, e : Tensor.c128, rhs : Tensor.c128) : Tensor.c128 =
    let
      val n = I.dim (d, 0)
      val nrhs = I.dim (rhs, 1)
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, nrhs]
      else
        let
          val dA = RealArray.array (n, 0.0)
          val lA = Array.array (Int.max (0, n - 1), cZero ())
          val d0 = #re (Tensor.get (d, [0]))
          val () = if not (Real.isFinite d0) orelse d0 <= 0.0 then
                     TensorError.fail (TensorError.NotPositiveDefinite, "solveSpdTridiagonal: non-positive diagonal")
                   else RealArray.update (dA, 0, d0)
          fun factor i =
            if i >= n - 1 then ()
            else
              let
                val di = RealArray.sub (dA, i)
                val ei = Tensor.get (e, [i])
                val li = {re = #re ei / di, im = ~ (#im ei) / di}
                val () = Array.update (lA, i, li)
                (* Overflow/underflow-safe |e_i|^2 / d_i = Re(e_i) * Re(l_i) - Im(e_i) * Im(l_i) *)
                val nextD = #re (Tensor.get (d, [i + 1])) - (#re ei * #re li - #im ei * #im li)
                val () = if not (Real.isFinite nextD) orelse nextD <= 0.0 then
                           TensorError.fail (TensorError.NotPositiveDefinite, "solveSpdTridiagonal: non-positive pivot")
                         else RealArray.update (dA, i + 1, nextD)
              in factor (i + 1) end
          val () = factor 0
          val bA = Array.tabulate (n * nrhs, fn idx => Tensor.get (rhs, [idx div nrhs, idx mod nrhs]))
          fun solveCol c =
            if c >= nrhs then ()
            else
              let
                fun fwd i = if i >= n then () else
                  let val v = cSub (Array.sub (bA, i * nrhs + c), cMul (Array.sub (lA, i - 1), Array.sub (bA, (i - 1) * nrhs + c)))
                  in Array.update (bA, i * nrhs + c, v); fwd (i + 1) end
                val () = fwd 1
                val dn1 = RealArray.sub (dA, n - 1)
                val bn1 = Array.sub (bA, (n - 1) * nrhs + c)
                val () = Array.update (bA, (n - 1) * nrhs + c, {re = #re bn1 / dn1, im = #im bn1 / dn1})
                fun bwd i = if i < 0 then () else
                  let
                    val di = RealArray.sub (dA, i)
                    val bi = Array.sub (bA, i * nrhs + c)
                    val sci = {re = #re bi / di, im = #im bi / di}
                    val v = cSub (sci, cMul (cConj (Array.sub (lA, i)), Array.sub (bA, (i + 1) * nrhs + c)))
                  in Array.update (bA, i * nrhs + c, v); bwd (i - 1) end
              in bwd (n - 2); solveCol (c + 1) end
          val () = solveCol 0
        in
          Tensor.tabulate TensorDtype.c128 ([n, nrhs], fn [i, j] => Array.sub (bA, i * nrhs + j) | _ => cZero ())
        end
    end

  fun solveBanded2DC128 (kl : int, ku : int, ab : Tensor.c128, rhs : Tensor.c128) : Tensor.c128 =
    let
      val n = I.dim (ab, 1)
      val nrhs = I.dim (rhs, 1)
    in
      if n = 0 then Tensor.zeros TensorDtype.c128 [0, nrhs]
      else
        let
          val kv = kl + ku
          val ldab = 2 * kl + ku + 1
          (* Store ab_work[row, j] with band offset: matrix A(i, j) sits at bandRow = kv + i - j *)
          val work = Array.array (ldab * n, cZero ())
          val () =
            let
              fun cpR r = if r >= kl + ku + 1 then () else
                let fun cpC c = if c >= n then () else
                      (Array.update (work, (kl + r) * n + c, Tensor.get (ab, [r, c])); cpC (c + 1))
                in cpC 0; cpR (r + 1) end
            in cpR 0 end
          val bA = Array.tabulate (n * nrhs, fn idx => Tensor.get (rhs, [idx div nrhs, idx mod nrhs]))
          fun getAB (r, c) = Array.sub (work, r * n + c)
          fun setAB (r, c, v) = Array.update (work, r * n + c, v)

          fun step j =
            if j >= n - 1 then ()
            else
              let
                val km = Int.min (kl, n - 1 - j)
                fun findPiv (off, bestOff, bestV) =
                  if off > km then bestOff
                  else let val v = cAbs (getAB (kv + off, j))
                       in if v > bestV then findPiv (off + 1, off, v) else findPiv (off + 1, bestOff, bestV) end
                val jp = findPiv (1, 0, cAbs (getAB (kv, j)))
                val pivRow = j + jp
                val diag = getAB (kv + jp, j)
                val () = if cIsZero diag then TensorError.fail (TensorError.SingularMatrix, "solveBanded: singular matrix") else ()
                val ju = Int.min (n - 1, j + kv)
                val () =
                  if jp <> 0 then
                    let
                      fun swC c = if c > ju then () else
                        let
                          val r1 = kv + j - c
                          val r2 = kv + pivRow - c
                          val tmp = getAB (r1, c)
                        in setAB (r1, c, getAB (r2, c)); setAB (r2, c, tmp); swC (c + 1) end
                      fun swB c = if c >= nrhs then () else
                        let
                          val tmp = Array.sub (bA, j * nrhs + c)
                        in
                          Array.update (bA, j * nrhs + c, Array.sub (bA, pivRow * nrhs + c));
                          Array.update (bA, pivRow * nrhs + c, tmp);
                          swB (c + 1)
                        end
                    in swC j; swB 0 end
                  else ()
                val () =
                  let
                    fun elimRow i =
                      if i > km then ()
                      else
                        let
                          val mult = cDiv (getAB (kv + i, j), diag)
                          fun elimC c = if c > ju then () else
                            let
                              val cur = getAB (kv + (j + i) - c, c)
                              val top = getAB (kv + j - c, c)
                            in setAB (kv + (j + i) - c, c, cSub (cur, cMul (mult, top))); elimC (c + 1) end
                          fun elimB c = if c >= nrhs then () else
                            let
                              val cur = Array.sub (bA, (j + i) * nrhs + c)
                              val top = Array.sub (bA, j * nrhs + c)
                            in Array.update (bA, (j + i) * nrhs + c, cSub (cur, cMul (mult, top))); elimB (c + 1) end
                        in elimC (j + 1); elimB 0; elimRow (i + 1) end
                  in elimRow 1 end
              in
                step (j + 1)
              end
          val () = step 0
          val dLast = getAB (kv, n - 1)
          val () = if cIsZero dLast then TensorError.fail (TensorError.SingularMatrix, "solveBanded: singular matrix") else ()
          (* Back substitution *)
          fun backCol c =
            if c >= nrhs then ()
            else
              let
                fun bwd i =
                  if i < 0 then ()
                  else
                    let
                      val jEnd = Int.min (n - 1, i + kv)
                      fun dot (j, acc) =
                        if j > jEnd then acc
                        else dot (j + 1, cAdd (acc, cMul (getAB (kv + i - j, j), Array.sub (bA, j * nrhs + c))))
                      val num = cSub (Array.sub (bA, i * nrhs + c), dot (i + 1, cZero ()))
                    in
                      Array.update (bA, i * nrhs + c, cDiv (num, getAB (kv, i)));
                      bwd (i - 1)
                    end
              in bwd (n - 1); backCol (c + 1) end
          val () = backCol 0
        in
          Tensor.tabulate TensorDtype.c128 ([n, nrhs], fn [i, j] => Array.sub (bA, i * nrhs + j) | _ => cZero ())
        end
    end
end
