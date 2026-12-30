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

  (* ====================================================================== *)
  (* Pillar 2 (P2.M2): Format conversions, Banded/Packed factorizations,    *)
  (* Equilibration, Hager-Higham condition estimation, Iterative refinement *)
  (* expert solvers (gesvx/posvx/sysvx), Levinson-Durbin/Trench Toeplitz,   *)
  (* MGS+reorth/Householder orth, and Cholesky/QR rank-1 updates.           *)
  (* ====================================================================== *)

  datatype pack_kind = PackTriangular | PackSymmetric | PackHermitian
  datatype orth_method = OrthMgsReorth | OrthHouseholder

  type 'a rfp = {transr : Blas.trans, uplo : uplo, n : int, data : 'a Tensor.t}

  type 'a packed_ldlt = {uplo : uplo, n : int, data : 'a Tensor.t, ipiv : Tensor.i64}

  type 'a expert_solve_result = {
    solution : 'a Tensor.t,
    rcond : real,
    ferr : Tensor.f64,
    berr : Tensor.f64,
    equilibrated : bool
  }

  fun uploToBlas Upper = Blas.Upper
    | uploToBlas Lower = Blas.Lower

  fun blasToUplo Blas.Upper = Upper
    | blasToUplo Blas.Lower = Lower

  fun packUpperIdx (i : int, j : int) : int = i + (j * (j + 1)) div 2
  fun packLowerIdx (n : int, i : int, j : int) : int = i + ((2 * n - j - 1) * j) div 2

  fun conjVal (dt : 'a TensorDtype.dtype, v : 'a) : 'a =
    if D.isComplex (D.id dt) then
      case (D.toC128Opt dt, D.fromC128Opt dt) of
        (SOME f, SOME g) => g (cConj (f v))
      | _ => v
    else v

  fun realVal (dt : 'a TensorDtype.dtype, v : 'a) : 'a =
    if D.isComplex (D.id dt) then
      case (D.toC128Opt dt, D.fromC128Opt dt) of
        (SOME f, SOME g) => g {re = #re (f v), im = 0.0}
      | _ => v
    else v

  fun zeroVal (opName : string, dt : 'a TensorDtype.dtype) : 'a =
    case D.ringOps dt of
      SOME r => #zero r
    | NONE => TensorError.fail (TensorError.UnsupportedDtype, opName ^ ": unsupported dtype " ^ D.name dt)

  fun checkMatrixLimit (opName : string, m : int, n : int) : unit =
    let
      val lim = TensorLimits.default
      val elems = IntInf.* (IntInf.fromInt m, IntInf.fromInt n)
    in
      if m < 0 orelse n < 0 then
        TensorError.fail (TensorError.InvalidShape, opName ^ ": negative matrix dimension")
      else if IntInf.> (elems, #maxElements lim) then
        TensorError.fail (TensorError.LimitExceeded, opName ^ ": matrix dimensions exceed resource limit")
      else ()
    end

  (* ---- Storage Format Conversions (`F01`/`F07`) ---- *)

  fun fullToPacked (up : uplo, a : 'a Tensor.t) : 'a Blas.packed =
    let
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "fullToPacked: expected 2-D matrix")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "fullToPacked: matrix must be square") else ()
      val dt = I.dtype a
      val len = (n * (n + 1)) div 2
      val av = I.toVector a
      val arr = Array.array (len, zeroVal ("fullToPacked", dt))
      val () =
        case up of
          Upper =>
            let
              fun loopJ j = if j >= n then () else
                let fun loopI i = if i > j then () else
                      (Array.update (arr, packUpperIdx (i, j), Vector.sub (av, i * n + j)); loopI (i + 1))
                in loopI 0; loopJ (j + 1) end
            in loopJ 0 end
        | Lower =>
            let
              fun loopJ j = if j >= n then () else
                let fun loopI i = if i >= n then () else
                      (Array.update (arr, packLowerIdx (n, i, j), Vector.sub (av, i * n + j)); loopI (i + 1))
                in loopI j; loopJ (j + 1) end
            in loopJ 0 end
    in
      {uplo = uploToBlas up, n = n, data = I.fromList dt ([len], Array.foldr op :: [] arr)}
    end

  fun packedToFull (kind : pack_kind, ap : 'a Blas.packed) : 'a Tensor.t =
    let
      val {uplo, n, data} = ap
      val () = checkMatrixLimit ("packedToFull", n, n)
      val len = (n * (n + 1)) div 2
      val () =
        case I.shape data of
          [l] => if l <> len then TensorError.fail (TensorError.ShapeMismatch, "packedToFull: invalid packed length") else ()
        | _ => TensorError.fail (TensorError.ShapeMismatch, "packedToFull: data must be 1-D")
      val dt = I.dtype data
      val z = zeroVal ("packedToFull", dt)
      val pv = I.toVector data
      fun elem (i, j) =
        case uplo of
          Blas.Upper =>
            if i <= j then
              let val v = Vector.sub (pv, packUpperIdx (i, j))
              in if i = j andalso kind = PackHermitian then realVal (dt, v) else v end
            else
              (case kind of
                 PackTriangular => z
               | PackSymmetric => Vector.sub (pv, packUpperIdx (j, i))
               | PackHermitian => conjVal (dt, Vector.sub (pv, packUpperIdx (j, i))))
        | Blas.Lower =>
            if i >= j then
              let val v = Vector.sub (pv, packLowerIdx (n, i, j))
              in if i = j andalso kind = PackHermitian then realVal (dt, v) else v end
            else
              (case kind of
                 PackTriangular => z
               | PackSymmetric => Vector.sub (pv, packLowerIdx (n, j, i))
               | PackHermitian => conjVal (dt, Vector.sub (pv, packLowerIdx (n, j, i))))
    in
      I.fromList dt ([n, n], List.tabulate (n * n, fn idx => elem (idx div n, idx mod n)))
    end

  fun fullToBanded (kl : int, ku : int, a : 'a Tensor.t) : 'a Blas.banded =
    let
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "fullToBanded: expected 2-D matrix")
      val () =
        if kl < 0 orelse ku < 0 then
          TensorError.fail (TensorError.InvalidShape, "fullToBanded: negative bandwidth")
        else ()
      val dt = I.dtype a
      val z = zeroVal ("fullToBanded", dt)
      val av = I.toVector a
      val rows = kl + ku + 1
      val data = I.fromList dt ([rows, n], List.tabulate (rows * n, fn idx =>
        let
          val r = idx div n
          val j = idx mod n
          val i = r - ku + j
        in
          if i >= 0 andalso i < m then Vector.sub (av, i * n + j) else z
        end))
    in
      {m = m, n = n, kl = kl, ku = ku, data = data}
    end

  fun bandedToFull (ab : 'a Blas.banded) : 'a Tensor.t =
    let
      val {m, n, kl, ku, data} = ab
      val () = checkMatrixLimit ("bandedToFull", m, n)
      val () =
        if kl < 0 orelse ku < 0 then TensorError.fail (TensorError.InvalidShape, "bandedToFull: negative bandwidth")
        else
          case I.shape data of
            [r, c] => if r <> kl + ku + 1 orelse c <> n then TensorError.fail (TensorError.ShapeMismatch, "bandedToFull: shape mismatch") else ()
          | _ => TensorError.fail (TensorError.ShapeMismatch, "bandedToFull: data must be 2-D")
      val dt = I.dtype data
      val z = zeroVal ("bandedToFull", dt)
      val bv = I.toVector data
    in
      I.fromList dt ([m, n], List.tabulate (m * n, fn idx =>
        let
          val i = idx div n
          val j = idx mod n
          val r = ku + i - j
        in
          if r >= 0 andalso r <= kl + ku then Vector.sub (bv, r * n + j) else z
        end))
    end

  fun fullToSymBanded (up : uplo, k : int, a : 'a Tensor.t) : 'a Blas.sym_banded =
    let
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "fullToSymBanded: expected 2-D matrix")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "fullToSymBanded: matrix must be square") else ()
      val () = if k < 0 then TensorError.fail (TensorError.InvalidShape, "fullToSymBanded: negative bandwidth") else ()
      val dt = I.dtype a
      val z = zeroVal ("fullToSymBanded", dt)
      val av = I.toVector a
      val rows = k + 1
      val data = I.fromList dt ([rows, n], List.tabulate (rows * n, fn idx =>
        let
          val r = idx div n
          val j = idx mod n
        in
          case up of
            Upper =>
              let val i = r - k + j
              in if i >= 0 andalso i <= j then Vector.sub (av, i * n + j) else z end
          | Lower =>
              let val i = r + j
              in if i >= j andalso i < n then Vector.sub (av, i * n + j) else z end
        end))
    in
      {uplo = uploToBlas up, n = n, k = k, data = data}
    end

  fun symBandedToFull (kind : pack_kind, ab : 'a Blas.sym_banded) : 'a Tensor.t =
    let
      val {uplo, n, k, data} = ab
      val () = checkMatrixLimit ("symBandedToFull", n, n)
      val () =
        if k < 0 then TensorError.fail (TensorError.InvalidShape, "symBandedToFull: negative bandwidth")
        else
          case I.shape data of
            [r, c] => if r <> k + 1 orelse c <> n then TensorError.fail (TensorError.ShapeMismatch, "symBandedToFull: shape mismatch") else ()
          | _ => TensorError.fail (TensorError.ShapeMismatch, "symBandedToFull: data must be 2-D")
      val dt = I.dtype data
      val z = zeroVal ("symBandedToFull", dt)
      val bv = I.toVector data
      fun elem (i, j) =
        case uplo of
          Blas.Upper =>
            if i <= j then
              if j - i <= k then
                let val v = Vector.sub (bv, (k + i - j) * n + j)
                in if i = j andalso kind = PackHermitian then realVal (dt, v) else v end
              else z
            else
              if i - j <= k then
                let val v = Vector.sub (bv, (k + j - i) * n + i)
                in
                  case kind of
                    PackTriangular => z
                  | PackSymmetric => v
                  | PackHermitian => conjVal (dt, v)
                end
              else z
        | Blas.Lower =>
            if i >= j then
              if i - j <= k then
                let val v = Vector.sub (bv, (i - j) * n + j)
                in if i = j andalso kind = PackHermitian then realVal (dt, v) else v end
              else z
            else
              if j - i <= k then
                let val v = Vector.sub (bv, (j - i) * n + i)
                in
                  case kind of
                    PackTriangular => z
                  | PackSymmetric => v
                  | PackHermitian => conjVal (dt, v)
                end
              else z
    in
      I.fromList dt ([n, n], List.tabulate (n * n, fn idx => elem (idx div n, idx mod n)))
    end

  fun fullToRfp (transr : Blas.trans, up : uplo, a : 'a Tensor.t) : 'a rfp =
    let
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "fullToRfp: expected 2-D matrix")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "fullToRfp: matrix must be square") else ()
      val dt = I.dtype a
      val isC = D.isComplex (D.id dt)
      val z = zeroVal ("fullToRfp", dt)
      val av = I.toVector a
      val k = n div 2
      val isOdd = n mod 2 = 1
      val (nr0, nc0) = if isOdd then (n, k + 1) else (n + 1, k)
      val buf = Array.array (nr0 * nc0, z)
      fun setB (r, c, v) = Array.update (buf, r * nc0 + c, v)
      fun getA (i, j) = Vector.sub (av, i * n + j)
      fun maybeConj v = if isC then conjVal (dt, v) else v
      val () =
        if n = 0 then ()
        else if isOdd then
          case up of
            Lower =>
              let
                fun lp1 j = if j > k then () else
                  let fun li i = if i >= n then () else (setB (i, j, getA (i, j)); li (i + 1))
                  in li j; lp1 (j + 1) end
                fun lp2 j = if j >= n then () else
                  let fun li i = if i >= n then () else (setB (j - k - 1, i - k, maybeConj (getA (i, j))); li (i + 1))
                  in li j; lp2 (j + 1) end
              in lp1 0; lp2 (k + 1) end
          | Upper =>
              let
                fun lp1 j = if j >= n then () else
                  let fun li i = if i > j then () else (setB (i, j - k, getA (i, j)); li (i + 1))
                  in li 0; lp1 (j + 1) end
                fun lp2 j = if j >= k then () else
                  let fun li i = if i > j then () else (setB (j + k + 1, i, maybeConj (getA (i, j))); li (i + 1))
                  in li 0; lp2 (j + 1) end
              in lp1 k; lp2 0 end
        else
          case up of
            Lower =>
              let
                fun lp1 j = if j >= k then () else
                  let fun li i = if i >= n then () else (setB (i + 1, j, getA (i, j)); li (i + 1))
                  in li j; lp1 (j + 1) end
                fun lp2 j = if j >= n then () else
                  let fun li i = if i >= n then () else (setB (j - k, i - k, maybeConj (getA (i, j))); li (i + 1))
                  in li j; lp2 (j + 1) end
              in lp1 0; lp2 k end
          | Upper =>
              let
                fun lp1 j = if j >= n then () else
                  let fun li i = if i > j then () else (setB (i, j - k, getA (i, j)); li (i + 1))
                  in li 0; lp1 (j + 1) end
                fun lp2 j = if j >= k then () else
                  let fun li i = if i > j then () else (setB (j + k + 1, i, maybeConj (getA (i, j))); li (i + 1))
                  in li 0; lp2 (j + 1) end
              in lp1 k; lp2 0 end
      val mat0 = I.fromList dt ([nr0, nc0], Array.foldr op :: [] buf)
      val outData =
        case transr of
          Blas.NoTrans => mat0
        | Blas.Trans => I.permute (mat0, [1, 0])
        | Blas.ConjTrans =>
            let val tr = I.permute (mat0, [1, 0])
            in if isC then Tensor.conj tr else tr end
    in
      {transr = transr, uplo = up, n = n, data = outData}
    end

  fun rfpToFull (kind : pack_kind, rf : 'a rfp) : 'a Tensor.t =
    let
      val {transr, uplo = up, n, data} = rf
      val () = checkMatrixLimit ("rfpToFull", n, n)
      val dt = I.dtype data
      val isC = D.isComplex (D.id dt)
      val z = zeroVal ("rfpToFull", dt)
      val k = n div 2
      val isOdd = n mod 2 = 1
      val (nr0, nc0) = if isOdd then (n, k + 1) else (n + 1, k)
      val normMat =
        case transr of
          Blas.NoTrans => data
        | Blas.Trans => I.permute (data, [1, 0])
        | Blas.ConjTrans =>
            let val tr = I.permute (data, [1, 0])
            in if isC then Tensor.conj tr else tr end
      val () =
        if n > 0 then
          case I.shape normMat of
            [r, c] => if r <> nr0 orelse c <> nc0 then TensorError.fail (TensorError.ShapeMismatch, "rfpToFull: invalid RFP shape") else ()
          | _ => TensorError.fail (TensorError.ShapeMismatch, "rfpToFull: RFP data must be 2-D")
        else ()
      val rv = I.toVector normMat
      fun getR (r, c) = Vector.sub (rv, r * nc0 + c)
      fun maybeConj v = if isC then conjVal (dt, v) else v
      val out = Array.array (n * n, z)
      fun setO (i, j, v) = Array.update (out, i * n + j, v)
      fun setPair (i, j, v0) =
        let
          val v = if i = j andalso kind = PackHermitian then realVal (dt, v0) else v0
        in
          setO (i, j, v);
          if i <> j then
            case kind of
              PackTriangular => ()
            | PackSymmetric => setO (j, i, v)
            | PackHermitian => setO (j, i, conjVal (dt, v))
          else ()
        end
      val () =
        if n = 0 then ()
        else if isOdd then
          case up of
            Lower =>
              let
                fun lp1 j = if j > k then () else
                  let fun li i = if i >= n then () else (setPair (i, j, getR (i, j)); li (i + 1))
                  in li j; lp1 (j + 1) end
                fun lp2 j = if j >= n then () else
                  let fun li i = if i >= n then () else (setPair (i, j, maybeConj (getR (j - k - 1, i - k))); li (i + 1))
                  in li j; lp2 (j + 1) end
              in lp1 0; lp2 (k + 1) end
          | Upper =>
              let
                fun lp1 j = if j >= n then () else
                  let fun li i = if i > j then () else (setPair (i, j, getR (i, j - k)); li (i + 1))
                  in li 0; lp1 (j + 1) end
                fun lp2 j = if j >= k then () else
                  let fun li i = if i > j then () else (setPair (i, j, maybeConj (getR (j + k + 1, i))); li (i + 1))
                  in li 0; lp2 (j + 1) end
              in lp1 k; lp2 0 end
        else
          case up of
            Lower =>
              let
                fun lp1 j = if j >= k then () else
                  let fun li i = if i >= n then () else (setPair (i, j, getR (i + 1, j)); li (i + 1))
                  in li j; lp1 (j + 1) end
                fun lp2 j = if j >= n then () else
                  let fun li i = if i >= n then () else (setPair (i, j, maybeConj (getR (j - k, i - k))); li (i + 1))
                  in li j; lp2 (j + 1) end
              in lp1 0; lp2 k end
          | Upper =>
              let
                fun lp1 j = if j >= n then () else
                  let fun li i = if i > j then () else (setPair (i, j, getR (i, j - k)); li (i + 1))
                  in li 0; lp1 (j + 1) end
                fun lp2 j = if j >= k then () else
                  let fun li i = if i > j then () else (setPair (i, j, maybeConj (getR (j + k + 1, i))); li (i + 1))
                  in li 0; lp2 (j + 1) end
              in lp1 k; lp2 0 end
    in
      I.fromList dt ([n, n], Array.foldr op :: [] out)
    end

  (* ---- Banded Cholesky (`pbtrf`/`pbtrs`) & Banded Determinants (`F03`/`F07`) ---- *)

  fun pbtrf2D (ab : 'a Blas.sym_banded) : 'a Blas.sym_banded =
    let
      val {uplo, n, k, data} = ab
      val dt = I.dtype data
      val () = checkSupportedFloatOrComplex ("pbtrf", dt)
      val () = checkFinite ("pbtrf", data)
      val () =
        if n < 0 orelse k < 0 then TensorError.fail (TensorError.InvalidShape, "pbtrf: negative dimension or bandwidth")
        else
          case I.shape data of
            [r, c] => if r <> k + 1 orelse c <> n then TensorError.fail (TensorError.ShapeMismatch, "pbtrf: shape mismatch") else ()
          | _ => TensorError.fail (TensorError.ShapeMismatch, "pbtrf: data must be 2-D")
      val (isC, d64, dC128) = upcastFloatOrComplex data
    in
      if n = 0 then ab
      else if isC then
        let
          val dv = I.toVector dC128
          val work = Array.tabulate ((k + 1) * n, fn i => Vector.sub (dv, i))
          fun getW (r, c) = Array.sub (work, r * n + c)
          fun setW (r, c, v) = Array.update (work, r * n + c, v)
          val () =
            case uplo of
              Blas.Lower =>
                let
                  fun loopJ j = if j >= n then () else
                    let
                      val dj = #re (getW (0, j))
                      val () = if not (Real.isFinite dj) orelse dj <= 0.0 then
                                 TensorError.fail (TensorError.NotPositiveDefinite, "pbtrf: not positive definite at step " ^ Int.toString j)
                               else ()
                      val ljj = Math.sqrt dj
                      val () = setW (0, j, {re = ljj, im = 0.0})
                      val kn = Int.min (k, n - 1 - j)
                      fun scaleCol r = if r > kn then () else
                        let val v = getW (r, j)
                        in setW (r, j, {re = #re v / ljj, im = #im v / ljj}); scaleCol (r + 1) end
                      val () = scaleCol 1
                      fun updC c = if c > kn then () else
                        let
                          val lcjConj = cConj (getW (c, j))
                          fun updR r = if r > kn then () else
                            (setW (r - c, j + c, cSub (getW (r - c, j + c), cMul (getW (r, j), lcjConj))); updR (r + 1))
                        in updR c; updC (c + 1) end
                    in updC 1; loopJ (j + 1) end
                in loopJ 0 end
            | Blas.Upper =>
                let
                  fun loopJ j = if j >= n then () else
                    let
                      val iLo = Int.max (0, j - k)
                      fun loopI i = if i >= j then () else
                        let
                          fun dot (p, acc) = if p >= i then acc else
                            dot (p + 1, cAdd (acc, cMul (cConj (getW (k + p - i, i)), getW (k + p - j, j))))
                          val num = cSub (getW (k + i - j, j), dot (iLo, cZero ()))
                          val uii = #re (getW (k, i))
                        in setW (k + i - j, j, {re = #re num / uii, im = #im num / uii}); loopI (i + 1) end
                      val () = loopI iLo
                      fun sumSq (p, acc) = if p >= j then acc else
                        let val {re, im} = getW (k + p - j, j) in sumSq (p + 1, acc + re * re + im * im) end
                      val dj = #re (getW (k, j)) - sumSq (iLo, 0.0)
                      val () = if not (Real.isFinite dj) orelse dj <= 0.0 then
                                 TensorError.fail (TensorError.NotPositiveDefinite, "pbtrf: not positive definite at step " ^ Int.toString j)
                               else ()
                    in setW (k, j, {re = Math.sqrt dj, im = 0.0}); loopJ (j + 1) end
                in loopJ 0 end
          val outC = I.fromList TensorDtype.c128 ([k + 1, n], Array.foldr op :: [] work)
        in
          {uplo = uplo, n = n, k = k, data = Tensor.cast dt outC}
        end
      else
        let
          val dv = I.toRealVector d64
          val work = RealArray.tabulate ((k + 1) * n, fn i => RealVector.sub (dv, i))
          fun getW (r, c) = RealArray.sub (work, r * n + c)
          fun setW (r, c, v) = RealArray.update (work, r * n + c, v)
          val () =
            case uplo of
              Blas.Lower =>
                let
                  fun loopJ j = if j >= n then () else
                    let
                      val dj = getW (0, j)
                      val () = if not (Real.isFinite dj) orelse dj <= 0.0 then
                                 TensorError.fail (TensorError.NotPositiveDefinite, "pbtrf: not positive definite at step " ^ Int.toString j)
                               else ()
                      val ljj = Math.sqrt dj
                      val () = setW (0, j, ljj)
                      val kn = Int.min (k, n - 1 - j)
                      fun scaleCol r = if r > kn then () else (setW (r, j, getW (r, j) / ljj); scaleCol (r + 1))
                      val () = scaleCol 1
                      fun updC c = if c > kn then () else
                        let
                          val lcj = getW (c, j)
                          fun updR r = if r > kn then () else
                            (setW (r - c, j + c, getW (r - c, j + c) - getW (r, j) * lcj); updR (r + 1))
                        in updR c; updC (c + 1) end
                    in updC 1; loopJ (j + 1) end
                in loopJ 0 end
            | Blas.Upper =>
                let
                  fun loopJ j = if j >= n then () else
                    let
                      val iLo = Int.max (0, j - k)
                      fun loopI i = if i >= j then () else
                        let
                          fun dot (p, acc) = if p >= i then acc else
                            dot (p + 1, acc + getW (k + p - i, i) * getW (k + p - j, j))
                          val num = getW (k + i - j, j) - dot (iLo, 0.0)
                        in setW (k + i - j, j, num / getW (k, i)); loopI (i + 1) end
                      val () = loopI iLo
                      fun sumSq (p, acc) = if p >= j then acc else
                        let val u = getW (k + p - j, j) in sumSq (p + 1, acc + u * u) end
                      val dj = getW (k, j) - sumSq (iLo, 0.0)
                      val () = if not (Real.isFinite dj) orelse dj <= 0.0 then
                                 TensorError.fail (TensorError.NotPositiveDefinite, "pbtrf: not positive definite at step " ^ Int.toString j)
                               else ()
                    in setW (k, j, Math.sqrt dj); loopJ (j + 1) end
                in loopJ 0 end
          val outR = I.fromRealVector ([k + 1, n], RealArray.vector work)
        in
          {uplo = uplo, n = n, k = k, data = Tensor.cast dt outR}
        end
    end

  fun pbtrs2D (fac : 'a Blas.sym_banded, rhs : 'a Tensor.t) : 'a Tensor.t =
    let
      val {uplo, n, data, ...} = fac
      val dt = I.dtype data
      val () = checkSupportedFloatOrComplex ("pbtrs", dt)
      val () = checkSameDtype ("pbtrs", data, rhs)
      val () = checkFinite ("pbtrs", data)
      val () = checkFinite ("pbtrs", rhs)
      val (vecMode, nrhs, b2) =
        case I.shape rhs of
          [r] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "pbtrs: rhs length mismatch") else (true, 1, I.unsqueeze (rhs, 1))
        | [r, c] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "pbtrs: rhs row mismatch") else (false, c, rhs)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "pbtrs: rhs must be 1-D or 2-D")
      val (tr1, tr2) =
        case uplo of
          Blas.Lower => (Blas.NoTrans, Blas.ConjTrans)
        | Blas.Upper => (Blas.ConjTrans, Blas.NoTrans)
      fun solveCol c =
        let
          val col = I.slice (b2, [I.All, I.Idx c])
          val y = Blas.tbsv {trans = tr1, diag = Blas.NonUnit} (fac, col)
        in
          Blas.tbsv {trans = tr2, diag = Blas.NonUnit} (fac, y)
        end
      val cols = List.tabulate (nrhs, solveCol)
      val out2 =
        if nrhs = 0 then Tensor.zeros dt [n, 0]
        else Tensor.stack {axis = 1} cols
    in
      if vecMode then I.squeeze (out2, SOME [1]) else out2
    end

  fun bandedSlogdet2D (ab : 'a Blas.banded) : {sign : 'a, logabsdet : real} =
    let
      val {m, n, kl, ku, data} = ab
      val dt = I.dtype data
      val () = checkSupportedFloatOrComplex ("bandedSlogdet", dt)
      val () = checkFinite ("bandedSlogdet", data)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "bandedSlogdet: matrix must be square") else ()
      val () =
        if kl < 0 orelse ku < 0 then TensorError.fail (TensorError.InvalidShape, "bandedSlogdet: negative bandwidth")
        else
          case I.shape data of
            [r, c] => if r <> kl + ku + 1 orelse c <> n then TensorError.fail (TensorError.ShapeMismatch, "bandedSlogdet: shape mismatch") else ()
          | _ => TensorError.fail (TensorError.ShapeMismatch, "bandedSlogdet: data must be 2-D")
      val (isC, d64, dC128) = upcastFloatOrComplex data
      fun fromC z = case D.fromC128Opt dt of SOME f => f z | NONE => zeroVal ("bandedSlogdet", dt)
      fun fromR x = case D.fromRealOpt dt of SOME f => f x | NONE => zeroVal ("bandedSlogdet", dt)
    in
      if n = 0 then
        {sign = if isC then fromC (cOne ()) else fromR 1.0, logabsdet = 0.0}
      else if isC then
        let
          val kv = kl + ku
          val ldab = 2 * kl + ku + 1
          val work = Array.array (ldab * n, cZero ())
          val () =
            let
              fun cpR r = if r >= kl + ku + 1 then () else
                let fun cpC c = if c >= n then () else (Array.update (work, (kl + r) * n + c, Tensor.get (dC128, [r, c])); cpC (c + 1))
                in cpC 0; cpR (r + 1) end
            in cpR 0 end
          fun getAB (r, c) = Array.sub (work, r * n + c)
          fun setAB (r, c, v) = Array.update (work, r * n + c, v)
          fun step (j, sgn, logAcc) =
            if j >= n then (sgn, logAcc)
            else
              let
                val km = Int.min (kl, n - 1 - j)
                fun findPiv (off, bOff, bV) =
                  if off > km then bOff
                  else let val v = cAbs (getAB (kv + off, j))
                       in if v > bV then findPiv (off + 1, off, v) else findPiv (off + 1, bOff, bV) end
                val jp = findPiv (1, 0, cAbs (getAB (kv, j)))
                val diag = getAB (kv + jp, j)
                val mag = cAbs diag
              in
                if Real.== (mag, 0.0) then (cZero (), Real.negInf)
                else
                  let
                    val ju = Int.min (n - 1, j + kv)
                    val sgn1 = if jp <> 0 then cNeg sgn else sgn
                    val () =
                      if jp <> 0 then
                        let
                          val pivRow = j + jp
                          fun swC c = if c > ju then () else
                            let val r1 = kv + j - c val r2 = kv + pivRow - c val tmp = getAB (r1, c)
                            in setAB (r1, c, getAB (r2, c)); setAB (r2, c, tmp); swC (c + 1) end
                        in swC j end
                      else ()
                    val () =
                      let
                        fun elimRow i = if i > km then () else
                          let
                            val mult = cDiv (getAB (kv + i, j), diag)
                            fun elimC c = if c > ju then () else
                              let val r = kv + (j + i) - c
                              in setAB (r, c, cSub (getAB (r, c), cMul (mult, getAB (kv + j - c, c)))); elimC (c + 1) end
                          in elimC (j + 1); elimRow (i + 1) end
                      in elimRow 1 end
                    val unitD = {re = #re diag / mag, im = #im diag / mag}
                  in
                    step (j + 1, cMul (sgn1, unitD), logAcc + Math.ln mag)
                  end
              end
          val (sgn, lad) = step (0, cOne (), 0.0)
        in
          {sign = fromC sgn, logabsdet = lad}
        end
      else
        let
          val kv = kl + ku
          val ldab = 2 * kl + ku + 1
          val work = RealArray.array (ldab * n, 0.0)
          val () =
            let
              fun cpR r = if r >= kl + ku + 1 then () else
                let fun cpC c = if c >= n then () else (RealArray.update (work, (kl + r) * n + c, Tensor.get (d64, [r, c])); cpC (c + 1))
                in cpC 0; cpR (r + 1) end
            in cpR 0 end
          fun getAB (r, c) = RealArray.sub (work, r * n + c)
          fun setAB (r, c, v) = RealArray.update (work, r * n + c, v)
          fun step (j, sgn, logAcc) =
            if j >= n then (sgn, logAcc)
            else
              let
                val km = Int.min (kl, n - 1 - j)
                fun findPiv (off, bOff, bV) =
                  if off > km then bOff
                  else let val v = Real.abs (getAB (kv + off, j))
                       in if v > bV then findPiv (off + 1, off, v) else findPiv (off + 1, bOff, bV) end
                val jp = findPiv (1, 0, Real.abs (getAB (kv, j)))
                val diag = getAB (kv + jp, j)
                val mag = Real.abs diag
              in
                if Real.== (mag, 0.0) then (0.0, Real.negInf)
                else
                  let
                    val ju = Int.min (n - 1, j + kv)
                    val sgn1 = if jp <> 0 then ~sgn else sgn
                    val sgn2 = if diag < 0.0 then ~sgn1 else sgn1
                    val () =
                      if jp <> 0 then
                        let
                          val pivRow = j + jp
                          fun swC c = if c > ju then () else
                            let val r1 = kv + j - c val r2 = kv + pivRow - c val tmp = getAB (r1, c)
                            in setAB (r1, c, getAB (r2, c)); setAB (r2, c, tmp); swC (c + 1) end
                        in swC j end
                      else ()
                    val () =
                      let
                        fun elimRow i = if i > km then () else
                          let
                            val mult = getAB (kv + i, j) / diag
                            fun elimC c = if c > ju then () else
                              let val r = kv + (j + i) - c
                              in setAB (r, c, getAB (r, c) - mult * getAB (kv + j - c, c)); elimC (c + 1) end
                          in elimC (j + 1); elimRow (i + 1) end
                      in elimRow 1 end
                  in
                    step (j + 1, sgn2, logAcc + Math.ln mag)
                  end
              end
          val (sgn, lad) = step (0, 1.0, 0.0)
        in
          {sign = fromR sgn, logabsdet = lad}
        end
    end

  fun bandedSpdSlogdet2D (ab : 'a Blas.sym_banded) : real =
    let
      val fac = pbtrf2D ab
      val {uplo, n, k, data} = fac
      val (isC, d64, dC128) = upcastFloatOrComplex data
      val diagRow = case uplo of Blas.Upper => k | Blas.Lower => 0
      fun lp (j, acc) =
        if j >= n then 2.0 * acc
        else
          let
            val d = if isC then #re (Tensor.get (dC128, [diagRow, j])) else Tensor.get (d64, [diagRow, j])
          in
            lp (j + 1, acc + Math.ln d)
          end
    in
      lp (0, 0.0)
    end

  (* ---- Packed Cholesky (`pptrf`/`pptrs`) & Packed Bunch-Kaufman (`sptrf`/`hptrf`) ---- *)

  fun pptrf2D (ap : 'a Blas.packed) : 'a Blas.packed =
    let
      val {uplo, n, data} = ap
      val dt = I.dtype data
      val () = checkSupportedFloatOrComplex ("pptrf", dt)
      val () = checkFinite ("pptrf", data)
      val len = (n * (n + 1)) div 2
      val () =
        if n < 0 then TensorError.fail (TensorError.InvalidShape, "pptrf: negative dimension")
        else
          case I.shape data of
            [l] => if l <> len then TensorError.fail (TensorError.ShapeMismatch, "pptrf: invalid packed length") else ()
          | _ => TensorError.fail (TensorError.ShapeMismatch, "pptrf: data must be 1-D")
      val (isC, d64, dC128) = upcastFloatOrComplex data
    in
      if n = 0 then ap
      else if isC then
        let
          val pv = I.toVector dC128
          val w = Array.tabulate (len, fn i => Vector.sub (pv, i))
          val () =
            case uplo of
              Blas.Upper =>
                let
                  fun loopJ j = if j >= n then () else
                    let
                      fun loopI i = if i >= j then () else
                        let
                          fun dot (p, acc) = if p >= i then acc else
                            dot (p + 1, cAdd (acc, cMul (cConj (Array.sub (w, packUpperIdx (p, i))), Array.sub (w, packUpperIdx (p, j)))))
                          val num = cSub (Array.sub (w, packUpperIdx (i, j)), dot (0, cZero ()))
                          val uii = #re (Array.sub (w, packUpperIdx (i, i)))
                        in Array.update (w, packUpperIdx (i, j), {re = #re num / uii, im = #im num / uii}); loopI (i + 1) end
                      val () = loopI 0
                      fun sumSq (p, acc) = if p >= j then acc else
                        let val {re, im} = Array.sub (w, packUpperIdx (p, j)) in sumSq (p + 1, acc + re * re + im * im) end
                      val dj = #re (Array.sub (w, packUpperIdx (j, j))) - sumSq (0, 0.0)
                      val () = if not (Real.isFinite dj) orelse dj <= 0.0 then
                                 TensorError.fail (TensorError.NotPositiveDefinite, "pptrf: not positive definite at step " ^ Int.toString j)
                               else ()
                    in Array.update (w, packUpperIdx (j, j), {re = Math.sqrt dj, im = 0.0}); loopJ (j + 1) end
                in loopJ 0 end
            | Blas.Lower =>
                let
                  fun loopJ j = if j >= n then () else
                    let
                      val dj = #re (Array.sub (w, packLowerIdx (n, j, j)))
                      val () = if not (Real.isFinite dj) orelse dj <= 0.0 then
                                 TensorError.fail (TensorError.NotPositiveDefinite, "pptrf: not positive definite at step " ^ Int.toString j)
                               else ()
                      val ljj = Math.sqrt dj
                      val () = Array.update (w, packLowerIdx (n, j, j), {re = ljj, im = 0.0})
                      fun sc i = if i >= n then () else
                        let val v = Array.sub (w, packLowerIdx (n, i, j))
                        in Array.update (w, packLowerIdx (n, i, j), {re = #re v / ljj, im = #im v / ljj}); sc (i + 1) end
                      val () = sc (j + 1)
                      fun updC c = if c >= n then () else
                        let
                          val lcjConj = cConj (Array.sub (w, packLowerIdx (n, c, j)))
                          fun updR r = if r >= n then () else
                            let val idx = packLowerIdx (n, r, c)
                            in Array.update (w, idx, cSub (Array.sub (w, idx), cMul (Array.sub (w, packLowerIdx (n, r, j)), lcjConj))); updR (r + 1) end
                        in updR c; updC (c + 1) end
                    in updC (j + 1); loopJ (j + 1) end
                in loopJ 0 end
        in
          {uplo = uplo, n = n, data = Tensor.cast dt (I.fromList TensorDtype.c128 ([len], Array.foldr op :: [] w))}
        end
      else
        let
          val pv = I.toRealVector d64
          val w = RealArray.tabulate (len, fn i => RealVector.sub (pv, i))
          val () =
            case uplo of
              Blas.Upper =>
                let
                  fun loopJ j = if j >= n then () else
                    let
                      fun loopI i = if i >= j then () else
                        let
                          fun dot (p, acc) = if p >= i then acc else
                            dot (p + 1, acc + RealArray.sub (w, packUpperIdx (p, i)) * RealArray.sub (w, packUpperIdx (p, j)))
                          val num = RealArray.sub (w, packUpperIdx (i, j)) - dot (0, 0.0)
                        in RealArray.update (w, packUpperIdx (i, j), num / RealArray.sub (w, packUpperIdx (i, i))); loopI (i + 1) end
                      val () = loopI 0
                      fun sumSq (p, acc) = if p >= j then acc else
                        let val u = RealArray.sub (w, packUpperIdx (p, j)) in sumSq (p + 1, acc + u * u) end
                      val dj = RealArray.sub (w, packUpperIdx (j, j)) - sumSq (0, 0.0)
                      val () = if not (Real.isFinite dj) orelse dj <= 0.0 then
                                 TensorError.fail (TensorError.NotPositiveDefinite, "pptrf: not positive definite at step " ^ Int.toString j)
                               else ()
                    in RealArray.update (w, packUpperIdx (j, j), Math.sqrt dj); loopJ (j + 1) end
                in loopJ 0 end
            | Blas.Lower =>
                let
                  fun loopJ j = if j >= n then () else
                    let
                      val dj = RealArray.sub (w, packLowerIdx (n, j, j))
                      val () = if not (Real.isFinite dj) orelse dj <= 0.0 then
                                 TensorError.fail (TensorError.NotPositiveDefinite, "pptrf: not positive definite at step " ^ Int.toString j)
                               else ()
                      val ljj = Math.sqrt dj
                      val () = RealArray.update (w, packLowerIdx (n, j, j), ljj)
                      fun sc i = if i >= n then () else
                        (RealArray.update (w, packLowerIdx (n, i, j), RealArray.sub (w, packLowerIdx (n, i, j)) / ljj); sc (i + 1))
                      val () = sc (j + 1)
                      fun updC c = if c >= n then () else
                        let
                          val lcj = RealArray.sub (w, packLowerIdx (n, c, j))
                          fun updR r = if r >= n then () else
                            let val idx = packLowerIdx (n, r, c)
                            in RealArray.update (w, idx, RealArray.sub (w, idx) - RealArray.sub (w, packLowerIdx (n, r, j)) * lcj); updR (r + 1) end
                        in updR c; updC (c + 1) end
                    in updC (j + 1); loopJ (j + 1) end
                in loopJ 0 end
        in
          {uplo = uplo, n = n, data = Tensor.cast dt (I.fromRealVector ([len], RealArray.vector w))}
        end
    end

  fun pptrs2D (fac : 'a Blas.packed, rhs : 'a Tensor.t) : 'a Tensor.t =
    let
      val {uplo, n, data} = fac
      val dt = I.dtype data
      val () = checkSupportedFloatOrComplex ("pptrs", dt)
      val () = checkSameDtype ("pptrs", data, rhs)
      val () = checkFinite ("pptrs", data)
      val () = checkFinite ("pptrs", rhs)
      val (vecMode, nrhs, b2) =
        case I.shape rhs of
          [r] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "pptrs: rhs length mismatch") else (true, 1, I.unsqueeze (rhs, 1))
        | [r, c] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "pptrs: rhs row mismatch") else (false, c, rhs)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "pptrs: rhs must be 1-D or 2-D")
      val (tr1, tr2) =
        case uplo of
          Blas.Lower => (Blas.NoTrans, Blas.ConjTrans)
        | Blas.Upper => (Blas.ConjTrans, Blas.NoTrans)
      fun solveCol c =
        let
          val col = I.slice (b2, [I.All, I.Idx c])
          val y = Blas.tpsv {trans = tr1, diag = Blas.NonUnit} (fac, col)
        in
          Blas.tpsv {trans = tr2, diag = Blas.NonUnit} (fac, y)
        end
      val cols = List.tabulate (nrhs, solveCol)
      val out2 = if nrhs = 0 then Tensor.zeros dt [n, 0] else Tensor.stack {axis = 1} cols
    in
      if vecMode then I.squeeze (out2, SOME [1]) else out2
    end

  (* Packed Symmetric (isHerm=false) and Hermitian (isHerm=true) Bunch-Kaufman *)
  fun packedBkFactor2D (opName : string, isHerm : bool, ap : 'a Blas.packed) : 'a packed_ldlt =
    let
      val {uplo, n, data} = ap
      val dt = I.dtype data
      val () = checkSupportedFloatOrComplex (opName, dt)
      val () = checkFinite (opName, data)
      val len = (n * (n + 1)) div 2
      val () =
        if n < 0 then TensorError.fail (TensorError.InvalidShape, opName ^ ": negative dimension")
        else
          case I.shape data of
            [l] => if l <> len then TensorError.fail (TensorError.ShapeMismatch, opName ^ ": invalid packed length") else ()
          | _ => TensorError.fail (TensorError.ShapeMismatch, opName ^ ": data must be 1-D")
      val (isC, d64, dC128) = upcastFloatOrComplex data
      val alphaBK = (1.0 + Math.sqrt 17.0) / 8.0
    in
      if n = 0 then
        {uplo = blasToUplo uplo, n = 0, data = data, ipiv = Tensor.zeros TensorDtype.i64 [0]}
      else
        let
          (* Work in C128 uniformly (exact for F64 with im=0) *)
          val w =
            if isC then
              let val pv = I.toVector dC128 in Array.tabulate (len, fn i => Vector.sub (pv, i)) end
            else
              let val pv = I.toRealVector d64 in Array.tabulate (len, fn i => {re = RealVector.sub (pv, i), im = 0.0}) end
          val ipiv = Array.array (n, 0)
          fun idxU (i, j) = if i <= j then packUpperIdx (i, j) else packUpperIdx (j, i)
          fun idxL (i, j) = if i >= j then packLowerIdx (n, i, j) else packLowerIdx (n, j, i)
          fun c1Abs ({re, im} : TensorDtype.complex128) = Real.abs re + Real.abs im
          fun adj z = if isHerm then cConj z else z
          fun forceDiag z = if isHerm then {re = #re z, im = 0.0} else z
          fun getSym (i, j) =
            case uplo of
              Blas.Upper =>
                if i < j then Array.sub (w, packUpperIdx (i, j))
                else if i = j then forceDiag (Array.sub (w, packUpperIdx (i, i)))
                else adj (Array.sub (w, packUpperIdx (j, i)))
            | Blas.Lower =>
                if i > j then Array.sub (w, packLowerIdx (n, i, j))
                else if i = j then forceDiag (Array.sub (w, packLowerIdx (n, i, i)))
                else adj (Array.sub (w, packLowerIdx (n, j, i)))
          fun setTri (i, j, v) =
            case uplo of
              Blas.Upper =>
                if i <= j then Array.update (w, packUpperIdx (i, j), if i = j then forceDiag v else v)
                else Array.update (w, packUpperIdx (j, i), adj v)
            | Blas.Lower =>
                if i >= j then Array.update (w, packLowerIdx (n, i, j), if i = j then forceDiag v else v)
                else Array.update (w, packLowerIdx (n, j, i), adj v)

          (* Swap rows/cols p and q (p < q) in the active trailing submatrix k..n-1.
             Do NOT swap already-factored L columns j < k (LAPACK dsptrf interleaved
             permutation form P_0 L_0 P_1 L_1 ... matches packedBkSolve2D). *)
          fun swapLower (kStart, p, q) =
            if p = q then ()
            else
              let
                val app = getSym (p, p)
                val aqq = getSym (q, q)
                val () = setTri (p, p, aqq)
                val () = setTri (q, q, app)
                val () = if isHerm then setTri (q, p, cConj (getSym (q, p))) else ()
                fun swMid i = if i >= q then () else
                  let
                    val wip = getSym (i, p)
                    val wqi = getSym (q, i)
                  in setTri (i, p, adj wqi); setTri (q, i, adj wip); swMid (i + 1) end
                fun swBelow i = if i >= n then () else
                  let val wip = getSym (i, p) val wiq = getSym (i, q)
                  in setTri (i, p, wiq); setTri (i, q, wip); swBelow (i + 1) end
                fun swLeft j = if j >= p then () else
                  let val wpj = getSym (p, j) val wqj = getSym (q, j)
                  in setTri (p, j, wqj); setTri (q, j, wpj); swLeft (j + 1) end
              in swMid (p + 1); swBelow (q + 1); swLeft kStart end

          fun swapUpper (kEnd, p, q) =
            if p = q then ()
            else
              let
                val app = getSym (p, p)
                val aqq = getSym (q, q)
                val () = setTri (p, p, aqq)
                val () = setTri (q, q, app)
                val () = if isHerm then setTri (p, q, cConj (getSym (p, q))) else ()
                fun swMid i = if i >= q then () else
                  let
                    val wpi = getSym (p, i)
                    val wiq = getSym (i, q)
                  in setTri (p, i, adj wiq); setTri (i, q, adj wpi); swMid (i + 1) end
                fun swAbove i = if i >= p then () else
                  let val wip = getSym (i, p) val wiq = getSym (i, q)
                  in setTri (i, p, wiq); setTri (i, q, wip); swAbove (i + 1) end
                fun swRight j = if j > kEnd then () else
                  let val wpj = getSym (p, j) val wqj = getSym (q, j)
                  in setTri (p, j, wqj); setTri (q, j, wpj); swRight (j + 1) end
              in swMid (p + 1); swAbove 0; swRight (q + 1) end

          val () =
            case uplo of
              Blas.Lower =>
                let
                  fun factorK k =
                    if k >= n then ()
                    else
                      let
                        val absakk = c1Abs (getSym (k, k))
                        fun findMax (i, bestI, bestV) =
                          if i >= n then (bestI, bestV)
                          else let val v = c1Abs (getSym (i, k))
                               in if v > bestV then findMax (i + 1, i, v) else findMax (i + 1, bestI, bestV) end
                        val (imax, colmax) = if k + 1 < n then findMax (k + 1, k + 1, ~1.0) else (k, 0.0)
                      in
                        if Real.== (Real.max (absakk, colmax), 0.0) then
                          (Array.update (ipiv, k, k + 1); factorK (k + 1))
                        else
                          let
                            val (kstep, kp) =
                              if absakk >= alphaBK * colmax then (1, k)
                              else
                                let
                                  fun findRowMax (j, bestV) =
                                    if j >= n then bestV
                                    else if j = imax then findRowMax (j + 1, bestV)
                                    else findRowMax (j + 1, Real.max (bestV, c1Abs (getSym (imax, j))))
                                  val rowmax = findRowMax (k, 0.0)
                                in
                                  if absakk >= alphaBK * colmax * (colmax / rowmax) then (1, k)
                                  else if c1Abs (getSym (imax, imax)) >= alphaBK * rowmax then (1, imax)
                                  else (2, imax)
                                end
                            val kk = if kstep = 2 then k + 1 else k
                            val () = if kp <> kk then swapLower (k, kk, kp) else ()
                          in
                            if kstep = 1 then
                              let
                                val () = Array.update (ipiv, k, kp + 1)
                                val d = getSym (k, k)
                                val () =
                                  if k + 1 < n then
                                    let
                                      fun updJ j = if j >= n then () else
                                        let
                                          val ljk = cDiv (getSym (j, k), d)
                                          val ljkAdj = adj ljk
                                          fun updI i = if i >= n then () else
                                            (setTri (i, j, cSub (getSym (i, j), cMul (getSym (i, k), ljkAdj))); updI (i + 1))
                                        in updI j; updJ (j + 1) end
                                      val () = updJ (k + 1)
                                      fun scaleCol i = if i >= n then () else
                                        (setTri (i, k, cDiv (getSym (i, k), d)); scaleCol (i + 1))
                                    in scaleCol (k + 1) end
                                  else ()
                              in factorK (k + 1) end
                            else
                              let
                                val () = Array.update (ipiv, k, ~(kp + 1))
                                val () = Array.update (ipiv, k + 1, ~(kp + 1))
                                val d11 = getSym (k, k)
                                val d21 = getSym (k + 1, k)
                                val d12 = adj d21
                                val d22 = getSym (k + 1, k + 1)
                                val det = cSub (cMul (d11, d22), cMul (d12, d21))
                                val () =
                                  if k + 2 < n andalso not (cIsZero det) then
                                    let
                                      (* Solve [l_ik, l_i,k+1] * D = [a_ik, a_i,k+1] => D^T * [l1; l2] = [a1; a2] *)
                                      val l1 = Array.array (n, cZero ())
                                      val l2 = Array.array (n, cZero ())
                                      fun compL i = if i >= n then () else
                                        let
                                          val a1 = getSym (i, k)
                                          val a2 = getSym (i, k + 1)
                                          val x1 = cDiv (cSub (cMul (d22, a1), cMul (d21, a2)), det)
                                          val x2 = cDiv (cSub (cMul (d11, a2), cMul (d12, a1)), det)
                                        in Array.update (l1, i, x1); Array.update (l2, i, x2); compL (i + 1) end
                                      val () = compL (k + 2)
                                      fun updJ j = if j >= n then () else
                                        let
                                          val w1 = adj (Array.sub (l1, j))
                                          val w2 = adj (Array.sub (l2, j))
                                          fun updI i = if i >= n then () else
                                            let
                                              val sub1 = cMul (getSym (i, k), w1)
                                              val sub2 = cMul (getSym (i, k + 1), w2)
                                            in setTri (i, j, cSub (getSym (i, j), cAdd (sub1, sub2))); updI (i + 1) end
                                        in updI j; updJ (j + 1) end
                                      val () = updJ (k + 2)
                                      fun wrL i = if i >= n then () else
                                        (setTri (i, k, Array.sub (l1, i)); setTri (i, k + 1, Array.sub (l2, i)); wrL (i + 1))
                                    in wrL (k + 2) end
                                  else ()
                              in factorK (k + 2) end
                          end
                      end
                in factorK 0 end
            | Blas.Upper =>
                let
                  fun factorK k =
                    if k < 0 then ()
                    else
                      let
                        val absakk = c1Abs (getSym (k, k))
                        fun findMax (i, bestI, bestV) =
                          if i >= k then (bestI, bestV)
                          else let val v = c1Abs (getSym (i, k))
                               in if v > bestV then findMax (i + 1, i, v) else findMax (i + 1, bestI, bestV) end
                        val (imax, colmax) = if k > 0 then findMax (0, 0, ~1.0) else (k, 0.0)
                      in
                        if Real.== (Real.max (absakk, colmax), 0.0) then
                          (Array.update (ipiv, k, k + 1); factorK (k - 1))
                        else
                          let
                            val (kstep, kp) =
                              if absakk >= alphaBK * colmax then (1, k)
                              else
                                let
                                  fun findRowMax (j, bestV) =
                                    if j > k then bestV
                                    else if j = imax then findRowMax (j + 1, bestV)
                                    else findRowMax (j + 1, Real.max (bestV, c1Abs (getSym (imax, j))))
                                  val rowmax = findRowMax (0, 0.0)
                                in
                                  if absakk >= alphaBK * colmax * (colmax / rowmax) then (1, k)
                                  else if c1Abs (getSym (imax, imax)) >= alphaBK * rowmax then (1, imax)
                                  else (2, imax)
                                end
                            val kk = if kstep = 2 then k - 1 else k
                            val () = if kp <> kk then swapUpper (k, kp, kk) else ()
                          in
                            if kstep = 1 then
                              let
                                val () = Array.update (ipiv, k, kp + 1)
                                val d = getSym (k, k)
                                val () =
                                  if k > 0 then
                                    let
                                      fun updJ j = if j >= k then () else
                                        let
                                          val ujk = cDiv (getSym (j, k), d)
                                          val ujkAdj = adj ujk
                                          fun updI i = if i > j then () else
                                            (setTri (i, j, cSub (getSym (i, j), cMul (getSym (i, k), ujkAdj))); updI (i + 1))
                                        in updI 0; updJ (j + 1) end
                                      val () = updJ 0
                                      fun scaleCol i = if i >= k then () else
                                        (setTri (i, k, cDiv (getSym (i, k), d)); scaleCol (i + 1))
                                    in scaleCol 0 end
                                  else ()
                              in factorK (k - 1) end
                            else
                              let
                                val () = Array.update (ipiv, k, ~(kp + 1))
                                val () = Array.update (ipiv, k - 1, ~(kp + 1))
                                val d11 = getSym (k - 1, k - 1)
                                val d12 = getSym (k - 1, k)
                                val d21 = adj d12
                                val d22 = getSym (k, k)
                                val det = cSub (cMul (d11, d22), cMul (d12, d21))
                                val () =
                                  if k - 1 > 0 andalso not (cIsZero det) then
                                    let
                                      val u1 = Array.array (k - 1, cZero ())
                                      val u2 = Array.array (k - 1, cZero ())
                                      fun compU i = if i >= k - 1 then () else
                                        let
                                          val a1 = getSym (i, k - 1)
                                          val a2 = getSym (i, k)
                                          val x1 = cDiv (cSub (cMul (d22, a1), cMul (d21, a2)), det)
                                          val x2 = cDiv (cSub (cMul (d11, a2), cMul (d12, a1)), det)
                                        in Array.update (u1, i, x1); Array.update (u2, i, x2); compU (i + 1) end
                                      val () = compU 0
                                      fun updJ j = if j >= k - 1 then () else
                                        let
                                          val w1 = adj (Array.sub (u1, j))
                                          val w2 = adj (Array.sub (u2, j))
                                          fun updI i = if i > j then () else
                                            let
                                              val s1 = cMul (getSym (i, k - 1), w1)
                                              val s2 = cMul (getSym (i, k), w2)
                                            in setTri (i, j, cSub (getSym (i, j), cAdd (s1, s2))); updI (i + 1) end
                                        in updI 0; updJ (j + 1) end
                                      val () = updJ 0
                                      fun wrU i = if i >= k - 1 then () else
                                        (setTri (i, k - 1, Array.sub (u1, i)); setTri (i, k, Array.sub (u2, i)); wrU (i + 1))
                                    in wrU 0 end
                                  else ()
                              in factorK (k - 2) end
                          end
                      end
                in factorK (n - 1) end

          val outData =
            if isC then
              Tensor.cast dt (I.fromList TensorDtype.c128 ([len], Array.foldr op :: [] w))
            else
              Tensor.cast dt (I.fromRealVector ([len], RealVector.tabulate (len, fn i => #re (Array.sub (w, i)))))
          val ipivTen = I.fromList TensorDtype.i64 ([n], List.tabulate (n, fn i => Int64.fromInt (Array.sub (ipiv, i))))
        in
          {uplo = blasToUplo uplo, n = n, data = outData, ipiv = ipivTen}
        end
    end

  fun packedBkSolve2D (opName : string, isHerm : bool, fac : 'a packed_ldlt, rhs : 'a Tensor.t) : 'a Tensor.t =
    let
      val {uplo, n, data, ipiv} = fac
      val dt = I.dtype data
      val () = checkSupportedFloatOrComplex (opName, dt)
      val () = checkSameDtype (opName, data, rhs)
      val () = checkFinite (opName, data)
      val () = checkFinite (opName, rhs)
      val (vecMode, nrhs, b2) =
        case I.shape rhs of
          [r] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, opName ^ ": rhs length mismatch") else (true, 1, I.unsqueeze (rhs, 1))
        | [r, c] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, opName ^ ": rhs row mismatch") else (false, c, rhs)
        | _ => TensorError.fail (TensorError.ShapeMismatch, opName ^ ": rhs must be 1-D or 2-D")
      val (isC, d64, dC128) = upcastFloatOrComplex data
      val (_, b64, bC128) = upcastFloatOrComplex b2
    in
      if n = 0 orelse nrhs = 0 then
        if vecMode then Tensor.zeros dt [n] else Tensor.zeros dt [n, nrhs]
      else
        let
          val len = (n * (n + 1)) div 2
          val w =
            if isC then let val pv = I.toVector dC128 in Array.tabulate (len, fn i => Vector.sub (pv, i)) end
            else let val pv = I.toRealVector d64 in Array.tabulate (len, fn i => {re = RealVector.sub (pv, i), im = 0.0}) end
          val ipivA = Array.tabulate (n, fn i => Int64.toInt (Tensor.get (ipiv, [i])))
          val x =
            if isC then Array.tabulate (n * nrhs, fn idx => Tensor.get (bC128, [idx div nrhs, idx mod nrhs]))
            else Array.tabulate (n * nrhs, fn idx => {re = Tensor.get (b64, [idx div nrhs, idx mod nrhs]), im = 0.0})
          fun getX (r, c) = Array.sub (x, r * nrhs + c)
          fun setX (r, c, v) = Array.update (x, r * nrhs + c, v)
          fun adj z = if isHerm then cConj z else z
          fun swapRows (r1, r2) =
            if r1 = r2 then ()
            else
              let fun lp c = if c >= nrhs then () else
                    let val tmp = getX (r1, c) in setX (r1, c, getX (r2, c)); setX (r2, c, tmp); lp (c + 1) end
              in lp 0 end
          fun getL (i, j) = Array.sub (w, packLowerIdx (n, i, j))
          fun getU (i, j) = Array.sub (w, packUpperIdx (i, j))
          val () =
            case uplo of
              Lower =>
                let
                  (* Forward solve L D y = P b *)
                  fun fwd k =
                    if k >= n then ()
                    else
                      let val pv = Array.sub (ipivA, k)
                      in
                        if pv > 0 then
                          let
                            val kp = pv - 1
                            val () = swapRows (k, kp)
                            val () =
                              let
                                fun elimI i = if i >= n then () else
                                  let
                                    val lik = getL (i, k)
                                    fun col c = if c >= nrhs then () else
                                      (setX (i, c, cSub (getX (i, c), cMul (lik, getX (k, c)))); col (c + 1))
                                  in col 0; elimI (i + 1) end
                              in elimI (k + 1) end
                            val d = getL (k, k)
                            val () = if cIsZero d then TensorError.fail (TensorError.SingularMatrix, opName ^ ": singular factor") else ()
                            fun sc c = if c >= nrhs then () else (setX (k, c, cDiv (getX (k, c), d)); sc (c + 1))
                          in sc 0; fwd (k + 1) end
                        else
                          let
                            val kp = (~pv) - 1
                            val () = swapRows (k + 1, kp)
                            val () =
                              let
                                fun elimI i = if i >= n then () else
                                  let
                                    val l1 = getL (i, k)
                                    val l2 = getL (i, k + 1)
                                    fun col c = if c >= nrhs then () else
                                      (setX (i, c, cSub (getX (i, c), cAdd (cMul (l1, getX (k, c)), cMul (l2, getX (k + 1, c))))); col (c + 1))
                                  in col 0; elimI (i + 1) end
                              in elimI (k + 2) end
                            val d11 = getL (k, k)
                            val d21 = getL (k + 1, k)
                            val d12 = adj d21
                            val d22 = getL (k + 1, k + 1)
                            val det = cSub (cMul (d11, d22), cMul (d12, d21))
                            val () = if cIsZero det then TensorError.fail (TensorError.SingularMatrix, opName ^ ": singular 2x2 pivot") else ()
                            fun slv c = if c >= nrhs then () else
                              let
                                val b1 = getX (k, c)
                                val b2v = getX (k + 1, c)
                                val y1 = cDiv (cSub (cMul (d22, b1), cMul (d12, b2v)), det)
                                val y2 = cDiv (cSub (cMul (d11, b2v), cMul (d21, b1)), det)
                              in setX (k, c, y1); setX (k + 1, c, y2); slv (c + 1) end
                          in slv 0; fwd (k + 2) end
                      end
                  val () = fwd 0
                  (* Back solve L^H x = y *)
                  fun bwd k =
                    if k < 0 then ()
                    else
                      let val pv = Array.sub (ipivA, k)
                      in
                        if pv > 0 then
                          let
                            val kp = pv - 1
                            fun col c = if c >= nrhs then () else
                              let
                                fun dot (i, acc) = if i >= n then acc else
                                  dot (i + 1, cAdd (acc, cMul (adj (getL (i, k)), getX (i, c))))
                              in setX (k, c, cSub (getX (k, c), dot (k + 1, cZero ()))); col (c + 1) end
                          in col 0; swapRows (k, kp); bwd (k - 1) end
                        else
                          let
                            val kp = (~pv) - 1
                            fun col c = if c >= nrhs then () else
                              let
                                fun dot (i, a1, a2) = if i >= n then (a1, a2) else
                                  dot (i + 1, cAdd (a1, cMul (adj (getL (i, k - 1)), getX (i, c))),
                                              cAdd (a2, cMul (adj (getL (i, k)), getX (i, c))))
                                val (s1, s2) = dot (k + 1, cZero (), cZero ())
                              in setX (k - 1, c, cSub (getX (k - 1, c), s1));
                                 setX (k, c, cSub (getX (k, c), s2));
                                 col (c + 1) end
                          in col 0; swapRows (k, kp); bwd (k - 2) end
                      end
                in bwd (n - 1) end
            | Upper =>
                let
                  (* Forward solve U D y = P b (walking k from n-1 down to 0) *)
                  fun fwd k =
                    if k < 0 then ()
                    else
                      let val pv = Array.sub (ipivA, k)
                      in
                        if pv > 0 then
                          let
                            val kp = pv - 1
                            val () = swapRows (k, kp)
                            val () =
                              let
                                fun elimI i = if i >= k then () else
                                  let
                                    val uik = getU (i, k)
                                    fun col c = if c >= nrhs then () else
                                      (setX (i, c, cSub (getX (i, c), cMul (uik, getX (k, c)))); col (c + 1))
                                  in col 0; elimI (i + 1) end
                              in elimI 0 end
                            val d = getU (k, k)
                            val () = if cIsZero d then TensorError.fail (TensorError.SingularMatrix, opName ^ ": singular factor") else ()
                            fun sc c = if c >= nrhs then () else (setX (k, c, cDiv (getX (k, c), d)); sc (c + 1))
                          in sc 0; fwd (k - 1) end
                        else
                          let
                            val kp = (~pv) - 1
                            val () = swapRows (k - 1, kp)
                            val () =
                              let
                                fun elimI i = if i >= k - 1 then () else
                                  let
                                    val u1 = getU (i, k - 1)
                                    val u2 = getU (i, k)
                                    fun col c = if c >= nrhs then () else
                                      (setX (i, c, cSub (getX (i, c), cAdd (cMul (u1, getX (k - 1, c)), cMul (u2, getX (k, c))))); col (c + 1))
                                  in col 0; elimI (i + 1) end
                              in elimI 0 end
                            val d11 = getU (k - 1, k - 1)
                            val d12 = getU (k - 1, k)
                            val d21 = adj d12
                            val d22 = getU (k, k)
                            val det = cSub (cMul (d11, d22), cMul (d12, d21))
                            val () = if cIsZero det then TensorError.fail (TensorError.SingularMatrix, opName ^ ": singular 2x2 pivot") else ()
                            fun slv c = if c >= nrhs then () else
                              let
                                val b1 = getX (k - 1, c)
                                val b2v = getX (k, c)
                                val y1 = cDiv (cSub (cMul (d22, b1), cMul (d12, b2v)), det)
                                val y2 = cDiv (cSub (cMul (d11, b2v), cMul (d21, b1)), det)
                              in setX (k - 1, c, y1); setX (k, c, y2); slv (c + 1) end
                          in slv 0; fwd (k - 2) end
                      end
                  val () = fwd (n - 1)
                  (* Back solve U^H x = y (walking k from 0 up to n-1) *)
                  fun bwd k =
                    if k >= n then ()
                    else
                      let val pv = Array.sub (ipivA, k)
                      in
                        if pv > 0 then
                          let
                            val kp = pv - 1
                            fun col c = if c >= nrhs then () else
                              let
                                fun dot (i, acc) = if i >= k then acc else
                                  dot (i + 1, cAdd (acc, cMul (adj (getU (i, k)), getX (i, c))))
                              in setX (k, c, cSub (getX (k, c), dot (0, cZero ()))); col (c + 1) end
                          in col 0; swapRows (k, kp); bwd (k + 1) end
                        else
                          let
                            val kp = (~pv) - 1
                            fun col c = if c >= nrhs then () else
                              let
                                fun dot (i, a1, a2) = if i >= k then (a1, a2) else
                                  dot (i + 1, cAdd (a1, cMul (adj (getU (i, k)), getX (i, c))),
                                              cAdd (a2, cMul (adj (getU (i, k + 1)), getX (i, c))))
                                val (s1, s2) = dot (0, cZero (), cZero ())
                              in setX (k, c, cSub (getX (k, c), s1));
                                 setX (k + 1, c, cSub (getX (k + 1, c), s2));
                                 col (c + 1) end
                          in col 0; swapRows (k, kp); bwd (k + 2) end
                      end
                in bwd 0 end
          val sol2 =
            if isC then
              Tensor.cast dt (I.fromList TensorDtype.c128 ([n, nrhs], Array.foldr op :: [] x))
            else
              Tensor.cast dt (I.fromRealVector ([n, nrhs], RealVector.tabulate (n * nrhs, fn i => #re (Array.sub (x, i)))))
        in
          if vecMode then I.squeeze (sol2, SOME [1]) else sol2
        end
    end

  (* ---- Equilibration (`geequ`/`poequ`) & Hager-Higham 1-Norm Condition (`gecon`/`pocon`) ---- *)

  fun geequ2D (a : 'a Tensor.t) : {r : Tensor.f64, c : Tensor.f64, rowcnd : real, colcnd : real, amax : real} =
    let
      val dt = I.dtype a
      val () = checkSupportedFloatOrComplex ("geequ", dt)
      val () = checkFinite ("geequ", a)
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "geequ: expected 2-D matrix")
      val (isC, a64, aC128) = upcastFloatOrComplex a
      val smlnum = FloatConst.safeMin
      val bignum = 1.0 / smlnum
      fun mag (i, j) = if isC then cAbs (Tensor.get (aC128, [i, j])) else Real.abs (Tensor.get (a64, [i, j]))
    in
      if m = 0 orelse n = 0 then
        {r = Tensor.ones TensorDtype.f64 [m], c = Tensor.ones TensorDtype.f64 [n],
         rowcnd = 1.0, colcnd = 1.0, amax = 0.0}
      else
        let
          val rArr = RealArray.array (m, 0.0)
          fun rowLoop (i, rcmin, rcmax) =
            if i >= m then (rcmin, rcmax)
            else
              let
                fun colMax (j, mx) = if j >= n then mx else colMax (j + 1, Real.max (mx, mag (i, j)))
                val rmx = colMax (0, 0.0)
                val () = RealArray.update (rArr, i, rmx)
              in rowLoop (i + 1, Real.min (rcmin, rmx), Real.max (rcmax, rmx)) end
          val (rcmin, rcmax) = rowLoop (0, bignum, 0.0)
          val amax = rcmax
          val () =
            if Real.== (rcmin, 0.0) then
              TensorError.fail (TensorError.SingularMatrix, "geequ: matrix has a zero row")
            else ()
          val () =
            let fun invR i = if i >= m then () else
                  (RealArray.update (rArr, i, 1.0 / Real.min (Real.max (RealArray.sub (rArr, i), smlnum), bignum)); invR (i + 1))
            in invR 0 end
          val rowcnd = Real.max (rcmin, smlnum) / Real.min (rcmax, bignum)

          val cArr = RealArray.array (n, 0.0)
          fun colLoop (j, ccmin, ccmax) =
            if j >= n then (ccmin, ccmax)
            else
              let
                fun rMax (i, mx) = if i >= m then mx else rMax (i + 1, Real.max (mx, RealArray.sub (rArr, i) * mag (i, j)))
                val cmx = rMax (0, 0.0)
                val () = RealArray.update (cArr, j, cmx)
              in colLoop (j + 1, Real.min (ccmin, cmx), Real.max (ccmax, cmx)) end
          val (ccmin, ccmax) = colLoop (0, bignum, 0.0)
          val () =
            if Real.== (ccmin, 0.0) then
              TensorError.fail (TensorError.SingularMatrix, "geequ: matrix has a zero column")
            else ()
          val () =
            let fun invC j = if j >= n then () else
                  (RealArray.update (cArr, j, 1.0 / Real.min (Real.max (RealArray.sub (cArr, j), smlnum), bignum)); invC (j + 1))
            in invC 0 end
          val colcnd = Real.max (ccmin, smlnum) / Real.min (ccmax, bignum)
        in
          {r = I.fromRealVector ([m], RealArray.vector rArr),
           c = I.fromRealVector ([n], RealArray.vector cArr),
           rowcnd = rowcnd, colcnd = colcnd, amax = amax}
        end
    end

  fun poequ2D (a : 'a Tensor.t) : {s : Tensor.f64, scond : real, amax : real} =
    let
      val dt = I.dtype a
      val () = checkSupportedFloatOrComplex ("poequ", dt)
      val () = checkFinite ("poequ", a)
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "poequ: expected 2-D matrix")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "poequ: matrix must be square") else ()
      val (isC, a64, aC128) = upcastFloatOrComplex a
    in
      if n = 0 then {s = Tensor.ones TensorDtype.f64 [0], scond = 1.0, amax = 0.0}
      else
        let
          val sArr = RealArray.array (n, 0.0)
          fun loop (i, smin, smax) =
            if i >= n then (smin, smax)
            else
              let
                val d = if isC then #re (Tensor.get (aC128, [i, i])) else Tensor.get (a64, [i, i])
                val () = if not (Real.isFinite d) orelse d <= 0.0 then
                           TensorError.fail (TensorError.NotPositiveDefinite, "poequ: non-positive diagonal at index " ^ Int.toString i)
                         else ()
                val () = RealArray.update (sArr, i, 1.0 / Math.sqrt d)
              in loop (i + 1, Real.min (smin, d), Real.max (smax, d)) end
          val d0 = if isC then #re (Tensor.get (aC128, [0, 0])) else Tensor.get (a64, [0, 0])
          val (smin, smax) = loop (0, d0, d0)
          val scond = Math.sqrt (Real.max (smin, FloatConst.safeMin) / smax)
        in
          {s = I.fromRealVector ([n], RealArray.vector sArr), scond = scond, amax = smax}
        end
    end

  (* Hager-Higham (1988) 1-norm estimator (`dlacn2`) for general real/complex operator *)
  fun hagerHigham1NormReal (n : int, applyOp : RealVector.vector -> RealVector.vector,
                            applyAdj : RealVector.vector -> RealVector.vector) : real =
    if n = 0 then 0.0
    else if n = 1 then
      Real.abs (RealVector.sub (applyOp (RealVector.fromList [1.0]), 0))
    else
      let
        fun vecL1 v = RealVector.foldl (fn (x, acc) => acc + Real.abs x) 0.0 v
        fun vecDot (u, v) =
          let fun lp (i, acc) = if i >= n then acc else lp (i + 1, acc + RealVector.sub (u, i) * RealVector.sub (v, i))
          in lp (0, 0.0) end
        val x0 = RealVector.tabulate (n, fn _ => 1.0 / Real.fromInt n)
        val v0 = applyOp x0
        val est0 = vecL1 v0
        val visited = Array.array (n, false)
        fun iter (k, x, v, est) =
          if k >= 5 then est
          else
            let
              val xi = RealVector.tabulate (n, fn i => if RealVector.sub (v, i) >= 0.0 then 1.0 else ~1.0)
              val z = applyAdj xi
              fun findMax (i, bi, bv) =
                if i >= n then (bi, bv)
                else let val a = Real.abs (RealVector.sub (z, i))
                     in if a > bv then findMax (i + 1, i, a) else findMax (i + 1, bi, bv) end
              val (jMax, zMax) = findMax (1, 0, Real.abs (RealVector.sub (z, 0)))
              val zx = vecDot (z, x)
            in
              if zMax <= zx orelse Array.sub (visited, jMax) then est
              else
                let
                  val () = Array.update (visited, jMax, true)
                  val ej = RealVector.tabulate (n, fn i => if i = jMax then 1.0 else 0.0)
                  val vNext = applyOp ej
                  val estNext = vecL1 vNext
                in
                  if estNext <= est then est
                  else iter (k + 1, ej, vNext, estNext)
                end
            end
        val est1 = iter (0, x0, v0, est0)
        (* Higham's alternating safeguard vector *)
        val xAlt = RealVector.tabulate (n, fn i =>
          let val sgn = if i mod 2 = 0 then 1.0 else ~1.0
          in sgn * (1.0 + Real.fromInt i / Real.fromInt (n - 1)) end)
        val vAlt = applyOp xAlt
        val estAlt = 2.0 * vecL1 vAlt / (3.0 * Real.fromInt n)
      in
        Real.max (est1, estAlt)
      end

  fun hagerHigham1NormC128 (n : int, applyOp : TensorDtype.complex128 vector -> TensorDtype.complex128 vector,
                            applyAdj : TensorDtype.complex128 vector -> TensorDtype.complex128 vector) : real =
    if n = 0 then 0.0
    else if n = 1 then
      cAbs (Vector.sub (applyOp (Vector.fromList [cOne ()]), 0))
    else
      let
        fun vecL1 v = Vector.foldl (fn (z, acc) => acc + cAbs z) 0.0 v
        fun vecDotRe (u, v) =
          let fun lp (i, acc) = if i >= n then acc else
                let val ui = Vector.sub (u, i) val vi = Vector.sub (v, i)
                in lp (i + 1, acc + #re ui * #re vi + #im ui * #im vi) end
          in lp (0, 0.0) end
        val x0 = Vector.tabulate (n, fn _ => {re = 1.0 / Real.fromInt n, im = 0.0})
        val v0 = applyOp x0
        val est0 = vecL1 v0
        val visited = Array.array (n, false)
        fun iter (k, x, v, est) =
          if k >= 5 then est
          else
            let
              val xi = Vector.tabulate (n, fn i =>
                let val vi = Vector.sub (v, i) val m = cAbs vi
                in if Real.== (m, 0.0) then cOne () else {re = #re vi / m, im = #im vi / m} end)
              val z = applyAdj xi
              fun findMax (i, bi, bv) =
                if i >= n then (bi, bv)
                else let val a = cAbs (Vector.sub (z, i))
                     in if a > bv then findMax (i + 1, i, a) else findMax (i + 1, bi, bv) end
              val (jMax, zMax) = findMax (1, 0, cAbs (Vector.sub (z, 0)))
              val zx = vecDotRe (z, x)
            in
              if zMax <= zx orelse Array.sub (visited, jMax) then est
              else
                let
                  val () = Array.update (visited, jMax, true)
                  val ej = Vector.tabulate (n, fn i => if i = jMax then cOne () else cZero ())
                  val vNext = applyOp ej
                  val estNext = vecL1 vNext
                in
                  if estNext <= est then est
                  else iter (k + 1, ej, vNext, estNext)
                end
            end
        val est1 = iter (0, x0, v0, est0)
        val xAlt = Vector.tabulate (n, fn i =>
          let val sgn = if i mod 2 = 0 then 1.0 else ~1.0
          in {re = sgn * (1.0 + Real.fromInt i / Real.fromInt (n - 1)), im = 0.0} end)
        val vAlt = applyOp xAlt
        val estAlt = 2.0 * vecL1 vAlt / (3.0 * Real.fromInt n)
      in
        Real.max (est1, estAlt)
      end

  fun solveLuFactorF64 (p : Tensor.i64, l : Tensor.f64, u : Tensor.f64, trans : bool, v : RealVector.vector) : RealVector.vector =
    let
      val n = RealVector.length v
      val bTen = I.fromRealVector ([n, 1], v)
    in
      if not trans then
        let
          val pb = Tensor.take {axis = SOME 0} (bTen, p)
          val y = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.NoTrans, diag = Blas.UnitDiag, alpha = 1.0} (l, pb)
          val x = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = 1.0} (u, y)
        in I.toRealVector x end
      else
        (* Solve A^T x = b => U^T L^T P x = b *)
        let
          val y = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.Trans, diag = Blas.NonUnit, alpha = 1.0} (u, bTen)
          val z = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.Trans, diag = Blas.UnitDiag, alpha = 1.0} (l, y)
          val zv = I.toRealVector z
          val out = RealArray.array (n, 0.0)
          fun unp i = if i >= n then () else
            (RealArray.update (out, Int64.toInt (Tensor.get (p, [i])), RealVector.sub (zv, i)); unp (i + 1))
          val () = unp 0
        in RealArray.vector out end
    end

  fun solveLuFactorC128 (p : Tensor.i64, l : Tensor.c128, u : Tensor.c128, conjTrans : bool,
                         v : TensorDtype.complex128 vector) : TensorDtype.complex128 vector =
    let
      val n = Vector.length v
      val bTen = I.fromList TensorDtype.c128 ([n, 1], Vector.foldr op :: [] v)
    in
      if not conjTrans then
        let
          val pb = Tensor.take {axis = SOME 0} (bTen, p)
          val y = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.NoTrans, diag = Blas.UnitDiag, alpha = cOne ()} (l, pb)
          val x = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.NoTrans, diag = Blas.NonUnit, alpha = cOne ()} (u, y)
        in I.toVector x end
      else
        let
          val y = Blas.trsm {side = Blas.Left, uplo = Blas.Upper, trans = Blas.ConjTrans, diag = Blas.NonUnit, alpha = cOne ()} (u, bTen)
          val z = Blas.trsm {side = Blas.Left, uplo = Blas.Lower, trans = Blas.ConjTrans, diag = Blas.UnitDiag, alpha = cOne ()} (l, y)
          val zv = I.toVector z
          val out = Array.array (n, cZero ())
          fun unp i = if i >= n then () else
            (Array.update (out, Int64.toInt (Tensor.get (p, [i])), Vector.sub (zv, i)); unp (i + 1))
          val () = unp 0
        in Array.vector out end
    end

  fun gecon2D (normKind : matrix_norm, a : 'a Tensor.t) : real =
    let
      val dt = I.dtype a
      val () = checkSupportedFloatOrComplex ("gecon", dt)
      val () = checkFinite ("gecon", a)
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "gecon: expected 2-D matrix")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "gecon: matrix must be square") else ()
      val useInf = case normKind of NormInf => true | NormOne => false
        | _ => TensorError.fail (TensorError.InvalidShape, "gecon: norm must be NormOne or NormInf")
      val anorm = Blas.geNorm (if useInf then Blas.MatNormInf else Blas.MatNormOne) a
    in
      if n = 0 then 1.0
      else if Real.== (anorm, 0.0) then 0.0
      else
        let
          val (isC, a64, aC128) = upcastFloatOrComplex a
        in
          if isC then
            let
              val {p, l, u, ...} = getrf2DC128 aC128
              fun hasZero i = if i >= n then false else if cIsZero (Tensor.get (u, [i, i])) then true else hasZero (i + 1)
            in
              if hasZero 0 then 0.0
              else
                let
                  val opF = fn v => solveLuFactorC128 (p, l, u, useInf, v)
                  val adjF = fn v => solveLuFactorC128 (p, l, u, not useInf, v)
                  val ainvNorm = hagerHigham1NormC128 (n, opF, adjF)
                in
                  if ainvNorm <= 0.0 orelse not (Real.isFinite ainvNorm) then 0.0
                  else Real.min (1.0, 1.0 / (anorm * ainvNorm))
                end
            end
          else
            let
              val {p, l, u, ...} = getrf2DF64 a64
              fun hasZero i = if i >= n then false else if Real.== (Tensor.get (u, [i, i]), 0.0) then true else hasZero (i + 1)
            in
              if hasZero 0 then 0.0
              else
                let
                  val opF = fn v => solveLuFactorF64 (p, l, u, useInf, v)
                  val adjF = fn v => solveLuFactorF64 (p, l, u, not useInf, v)
                  val ainvNorm = hagerHigham1NormReal (n, opF, adjF)
                in
                  if ainvNorm <= 0.0 orelse not (Real.isFinite ainvNorm) then 0.0
                  else Real.min (1.0, 1.0 / (anorm * ainvNorm))
                end
            end
        end
    end

  fun pocon2D (up : uplo, a : 'a Tensor.t) : real =
    let
      val dt = I.dtype a
      val () = checkSupportedFloatOrComplex ("pocon", dt)
      val () = checkFinite ("pocon", a)
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "pocon: expected 2-D matrix")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "pocon: matrix must be square") else ()
      val anorm = Blas.geNorm Blas.MatNormOne a
    in
      if n = 0 then 1.0
      else if Real.== (anorm, 0.0) then 0.0
      else
        let
          val (isC, a64, aC128) = upcastFloatOrComplex a
          val (tr1, upB, tr2) =
            case up of
              Lower => (Blas.NoTrans, Blas.Lower, Blas.ConjTrans)
            | Upper => (Blas.ConjTrans, Blas.Upper, Blas.NoTrans)
        in
          if isC then
            let
              val fac = potrf2DC128 (up, aC128)
              fun solveC v =
                let
                  val bT = I.fromList TensorDtype.c128 ([n, 1], Vector.foldr op :: [] v)
                  val y = Blas.trsm {side = Blas.Left, uplo = upB, trans = tr1, diag = Blas.NonUnit, alpha = cOne ()} (fac, bT)
                  val x = Blas.trsm {side = Blas.Left, uplo = upB, trans = tr2, diag = Blas.NonUnit, alpha = cOne ()} (fac, y)
                in I.toVector x end
              val ainvNorm = hagerHigham1NormC128 (n, solveC, solveC)
            in
              if ainvNorm <= 0.0 orelse not (Real.isFinite ainvNorm) then 0.0
              else Real.min (1.0, 1.0 / (anorm * ainvNorm))
            end
          else
            let
              val fac = potrf2DF64 (up, a64)
              val (tr1R, tr2R) = case up of Lower => (Blas.NoTrans, Blas.Trans) | Upper => (Blas.Trans, Blas.NoTrans)
              fun solveR v =
                let
                  val bT = I.fromRealVector ([n, 1], v)
                  val y = Blas.trsm {side = Blas.Left, uplo = upB, trans = tr1R, diag = Blas.NonUnit, alpha = 1.0} (fac, bT)
                  val x = Blas.trsm {side = Blas.Left, uplo = upB, trans = tr2R, diag = Blas.NonUnit, alpha = 1.0} (fac, y)
                in I.toRealVector x end
              val ainvNorm = hagerHigham1NormReal (n, solveR, solveR)
            in
              if ainvNorm <= 0.0 orelse not (Real.isFinite ainvNorm) then 0.0
              else Real.min (1.0, 1.0 / (anorm * ainvNorm))
            end
        end
    end

  (* ---- Iterative Refinement Expert Solvers (`gesvx`/`posvx`/`sysvx`) ---- *)

  fun refineRealColumn (n : int, aMat : Tensor.f64, bCol : RealVector.vector, xInit : RealVector.vector,
                        solveOp : RealVector.vector -> RealVector.vector,
                        solveAdj : RealVector.vector -> RealVector.vector)
    : RealVector.vector * real * real =
    let
      val aVec = I.toRealVector aMat
      val safeThresh = Real.fromInt (n + 1) * FloatConst.safeMin
      fun rowVec i = RealVector.tabulate (n, fn j => RealVector.sub (aVec, i * n + j))
      fun computeResidualAndBerr (x : RealVector.vector) : RealVector.vector * RealVector.vector * real =
        let
          val res = RealArray.array (n, 0.0)
          val work = RealArray.array (n, 0.0)
          fun lp (i, berrMax) =
            if i >= n then berrMax
            else
              let
                val bi = RealVector.sub (bCol, i)
                val rRow = rowVec i
                val negRow = RealVector.tabulate (n, fn j => ~(RealVector.sub (rRow, j)))
                (* Extended-precision residual r_i = b_i - sum_j A_{ij} x_j via DotAcc.dotAdd2 *)
                val ri = DotAcc.dotAdd2 (bi, negRow, x)
                val () = RealArray.update (res, i, ri)
                fun absDot (j, acc) = if j >= n then acc else
                  absDot (j + 1, acc + Real.abs (RealVector.sub (rRow, j)) * Real.abs (RealVector.sub (x, j)))
                val wi = Real.abs bi + absDot (0, 0.0)
                val () = RealArray.update (work, i, wi)
                val s = if wi > safeThresh then Real.abs ri / wi
                        else if Real.abs ri > 0.0 then (Real.abs ri + safeThresh) / (wi + safeThresh)
                        else 0.0
              in lp (i + 1, Real.max (berrMax, s)) end
          val berr = lp (0, 0.0)
        in
          (RealArray.vector res, RealArray.vector work, berr)
        end

      fun refineLoop (iter, x, prevBerr) =
        let
          val (res, work, berr) = computeResidualAndBerr x
        in
          if iter >= 5 orelse berr <= machEps orelse (iter > 0 andalso berr > 0.5 * prevBerr) then
            (x, res, work, berr)
          else
            let
              val dx = solveOp res
              val xNext = RealVector.tabulate (n, fn i => RealVector.sub (x, i) + RealVector.sub (dx, i))
            in
              refineLoop (iter + 1, xNext, berr)
            end
        end
      val (xFinal, resF, workF, berrF) = refineLoop (0, xInit, Real.posInf)
      (* Skeel forward error bound ferr = || |A^-1| * (|r| + (n+1)*eps*(|A||x| + |b|)) ||_inf / ||x||_inf *)
      val wScale = RealVector.tabulate (n, fn i =>
        Real.abs (RealVector.sub (resF, i)) + Real.fromInt (n + 1) * machEps * RealVector.sub (workF, i))
      val numEst = hagerHigham1NormReal (n,
        fn z =>
          let val sz = solveAdj z
          in RealVector.tabulate (n, fn i => RealVector.sub (wScale, i) * RealVector.sub (sz, i)) end,
        fn z =>
          solveOp (RealVector.tabulate (n, fn i => RealVector.sub (wScale, i) * RealVector.sub (z, i))))
      val xInf = RealVector.foldl (fn (v, mx) => Real.max (mx, Real.abs v)) 0.0 xFinal
      val ferr = if xInf > 0.0 then numEst / xInf else numEst
    in
      (xFinal, ferr, berrF)
    end

  fun refineC128Column (n : int, aMat : Tensor.c128, bCol : TensorDtype.complex128 vector,
                        xInit : TensorDtype.complex128 vector,
                        solveOp : TensorDtype.complex128 vector -> TensorDtype.complex128 vector,
                        solveAdj : TensorDtype.complex128 vector -> TensorDtype.complex128 vector)
    : TensorDtype.complex128 vector * real * real =
    let
      val aVec = I.toVector aMat
      val safeThresh = Real.fromInt (n + 1) * FloatConst.safeMin
      fun rowVec i = Vector.tabulate (n, fn j => Vector.sub (aVec, i * n + j))
      fun computeResidualAndBerr (x : TensorDtype.complex128 vector)
        : TensorDtype.complex128 vector * RealVector.vector * real =
        let
          val res = Array.array (n, cZero ())
          val work = RealArray.array (n, 0.0)
          fun lp (i, berrMax) =
            if i >= n then berrMax
            else
              let
                val bi = Vector.sub (bCol, i)
                val rRow = rowVec i
                val ax = DotAcc.complexDot2 (rRow, x)
                val ri = cSub (bi, ax)
                val () = Array.update (res, i, ri)
                fun absDot (j, acc) = if j >= n then acc else
                  absDot (j + 1, acc + cAbs (Vector.sub (rRow, j)) * cAbs (Vector.sub (x, j)))
                val wi = cAbs bi + absDot (0, 0.0)
                val () = RealArray.update (work, i, wi)
                val s = if wi > safeThresh then cAbs ri / wi
                        else if cAbs ri > 0.0 then (cAbs ri + safeThresh) / (wi + safeThresh)
                        else 0.0
              in lp (i + 1, Real.max (berrMax, s)) end
          val berr = lp (0, 0.0)
        in
          (Array.vector res, RealArray.vector work, berr)
        end
      fun refineLoop (iter, x, prevBerr) =
        let
          val (res, work, berr) = computeResidualAndBerr x
        in
          if iter >= 5 orelse berr <= machEps orelse (iter > 0 andalso berr > 0.5 * prevBerr) then
            (x, res, work, berr)
          else
            let
              val dx = solveOp res
              val xNext = Vector.tabulate (n, fn i => cAdd (Vector.sub (x, i), Vector.sub (dx, i)))
            in
              refineLoop (iter + 1, xNext, berr)
            end
        end
      val (xFinal, resF, workF, berrF) = refineLoop (0, xInit, Real.posInf)
      val wScale = RealVector.tabulate (n, fn i =>
        cAbs (Vector.sub (resF, i)) + Real.fromInt (n + 1) * machEps * RealVector.sub (workF, i))
      val numEst = hagerHigham1NormC128 (n,
        fn z =>
          let val sz = solveAdj z
          in Vector.tabulate (n, fn i =>
               let val w = RealVector.sub (wScale, i) val v = Vector.sub (sz, i)
               in {re = w * #re v, im = w * #im v} end) end,
        fn z =>
          solveOp (Vector.tabulate (n, fn i =>
            let val w = RealVector.sub (wScale, i) val v = Vector.sub (z, i)
            in {re = w * #re v, im = w * #im v} end)))
      val xInf = Vector.foldl (fn (v, mx) => Real.max (mx, cAbs v)) 0.0 xFinal
      val ferr = if xInf > 0.0 then numEst / xInf else numEst
    in
      (xFinal, ferr, berrF)
    end

  fun gesvx2D (equil : bool, a : 'a Tensor.t, b : 'a Tensor.t) : 'a expert_solve_result =
    let
      val dt = I.dtype a
      val () = checkSupportedFloatOrComplex ("gesvx", dt)
      val () = checkSameDtype ("gesvx", a, b)
      val () = checkFinite ("gesvx", a)
      val () = checkFinite ("gesvx", b)
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "gesvx: expected 2-D matrix a")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "gesvx: matrix a must be square") else ()
      val (vecMode, nrhs, b2) =
        case I.shape b of
          [r] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "gesvx: rhs length mismatch") else (true, 1, I.unsqueeze (b, 1))
        | [r, c] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "gesvx: rhs row mismatch") else (false, c, b)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "gesvx: rhs must be 1-D or 2-D")
    in
      if n = 0 orelse nrhs = 0 then
        {solution = if vecMode then Tensor.zeros dt [n] else Tensor.zeros dt [n, nrhs],
         rcond = 1.0, ferr = Tensor.zeros TensorDtype.f64 [nrhs], berr = Tensor.zeros TensorDtype.f64 [nrhs],
         equilibrated = false}
      else
        let
          val (isC, a64, aC128) = upcastFloatOrComplex a
          val (_, b64, bC128) = upcastFloatOrComplex b2
          val (doEq, rScale, cScale) =
            if not equil then (false, Tensor.ones TensorDtype.f64 [n], Tensor.ones TensorDtype.f64 [n])
            else
              let
                val {r, c, rowcnd, colcnd, amax} = geequ2D a
                val need = rowcnd < 0.1 orelse colcnd < 0.1 orelse amax < FloatConst.safeMin orelse amax > 1.0 / FloatConst.safeMin
              in (need, r, c) end
          val rVec = I.toRealVector rScale
          val cVec = I.toRealVector cScale
        in
          if isC then
            let
              val aWork =
                if not doEq then aC128
                else Tensor.tabulate TensorDtype.c128 ([n, n], fn [i, j] =>
                  let val z = Tensor.get (aC128, [i, j]) val sc = RealVector.sub (rVec, i) * RealVector.sub (cVec, j)
                  in {re = sc * #re z, im = sc * #im z} end | _ => cZero ())
              val bWork =
                if not doEq then bC128
                else Tensor.tabulate TensorDtype.c128 ([n, nrhs], fn [i, j] =>
                  let val z = Tensor.get (bC128, [i, j]) val sc = RealVector.sub (rVec, i)
                  in {re = sc * #re z, im = sc * #im z} end | _ => cZero ())
              val {p, l, u, ...} = getrf2DC128 aWork
              val () =
                let fun chk i = if i >= n then () else
                      if cIsZero (Tensor.get (u, [i, i])) then TensorError.fail (TensorError.SingularMatrix, "gesvx: matrix is singular")
                      else chk (i + 1)
                in chk 0 end
              val opF = fn v => solveLuFactorC128 (p, l, u, false, v)
              val adjF = fn v => solveLuFactorC128 (p, l, u, true, v)
              val anorm = Blas.geNorm Blas.MatNormOne aWork
              val ainvNorm = hagerHigham1NormC128 (n, opF, adjF)
              val rcond = if anorm > 0.0 andalso ainvNorm > 0.0 andalso Real.isFinite ainvNorm
                          then Real.min (1.0, 1.0 / (anorm * ainvNorm)) else 0.0
              val colRes = List.tabulate (nrhs, fn j =>
                let
                  val bj = Vector.tabulate (n, fn i => Tensor.get (bWork, [i, j]))
                  val x0 = opF bj
                  val (xRef, fe, be) = refineC128Column (n, aWork, bj, x0, opF, adjF)
                  val xUn =
                    if not doEq then xRef
                    else Vector.tabulate (n, fn i =>
                      let val v = Vector.sub (xRef, i) val ci = RealVector.sub (cVec, i)
                      in {re = ci * #re v, im = ci * #im v} end)
                in (xUn, fe, be) end)
              val solC = Tensor.tabulate TensorDtype.c128 ([n, nrhs], fn [i, j] => Vector.sub (#1 (List.nth (colRes, j)), i) | _ => cZero ())
              val solOut = Tensor.cast dt (if vecMode then I.squeeze (solC, SOME [1]) else solC)
            in
              {solution = solOut, rcond = rcond,
               ferr = I.fromList TensorDtype.f64 ([nrhs], List.map #2 colRes),
               berr = I.fromList TensorDtype.f64 ([nrhs], List.map #3 colRes),
               equilibrated = doEq}
            end
          else
            let
              val aWork =
                if not doEq then a64
                else Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] =>
                  Tensor.get (a64, [i, j]) * RealVector.sub (rVec, i) * RealVector.sub (cVec, j) | _ => 0.0)
              val bWork =
                if not doEq then b64
                else Tensor.tabulate TensorDtype.f64 ([n, nrhs], fn [i, j] =>
                  Tensor.get (b64, [i, j]) * RealVector.sub (rVec, i) | _ => 0.0)
              val {p, l, u, ...} = getrf2DF64 aWork
              val () =
                let fun chk i = if i >= n then () else
                      if Real.== (Tensor.get (u, [i, i]), 0.0) then TensorError.fail (TensorError.SingularMatrix, "gesvx: matrix is singular")
                      else chk (i + 1)
                in chk 0 end
              val opF = fn v => solveLuFactorF64 (p, l, u, false, v)
              val adjF = fn v => solveLuFactorF64 (p, l, u, true, v)
              val anorm = Blas.geNorm Blas.MatNormOne aWork
              val ainvNorm = hagerHigham1NormReal (n, opF, adjF)
              val rcond = if anorm > 0.0 andalso ainvNorm > 0.0 andalso Real.isFinite ainvNorm
                          then Real.min (1.0, 1.0 / (anorm * ainvNorm)) else 0.0
              val colRes = List.tabulate (nrhs, fn j =>
                let
                  val bj = RealVector.tabulate (n, fn i => Tensor.get (bWork, [i, j]))
                  val x0 = opF bj
                  val (xRef, fe, be) = refineRealColumn (n, aWork, bj, x0, opF, adjF)
                  val xUn =
                    if not doEq then xRef
                    else RealVector.tabulate (n, fn i => RealVector.sub (cVec, i) * RealVector.sub (xRef, i))
                in (xUn, fe, be) end)
              val solR = Tensor.tabulate TensorDtype.f64 ([n, nrhs], fn [i, j] => RealVector.sub (#1 (List.nth (colRes, j)), i) | _ => 0.0)
              val solOut = Tensor.cast dt (if vecMode then I.squeeze (solR, SOME [1]) else solR)
            in
              {solution = solOut, rcond = rcond,
               ferr = I.fromList TensorDtype.f64 ([nrhs], List.map #2 colRes),
               berr = I.fromList TensorDtype.f64 ([nrhs], List.map #3 colRes),
               equilibrated = doEq}
            end
        end
    end

  fun posvx2D (up : uplo, equil : bool, a : 'a Tensor.t, b : 'a Tensor.t) : 'a expert_solve_result =
    let
      val dt = I.dtype a
      val () = checkSupportedFloatOrComplex ("posvx", dt)
      val () = checkSameDtype ("posvx", a, b)
      val () = checkFinite ("posvx", a)
      val () = checkFinite ("posvx", b)
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "posvx: expected 2-D matrix a")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "posvx: matrix a must be square") else ()
      val (vecMode, nrhs, b2) =
        case I.shape b of
          [r] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "posvx: rhs length mismatch") else (true, 1, I.unsqueeze (b, 1))
        | [r, c] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "posvx: rhs row mismatch") else (false, c, b)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "posvx: rhs must be 1-D or 2-D")
    in
      if n = 0 orelse nrhs = 0 then
        {solution = if vecMode then Tensor.zeros dt [n] else Tensor.zeros dt [n, nrhs],
         rcond = 1.0, ferr = Tensor.zeros TensorDtype.f64 [nrhs], berr = Tensor.zeros TensorDtype.f64 [nrhs],
         equilibrated = false}
      else
        let
          val (isC, a64, aC128) = upcastFloatOrComplex a
          val (_, b64, bC128) = upcastFloatOrComplex b2
          val (doEq, sScale) =
            if not equil then (false, Tensor.ones TensorDtype.f64 [n])
            else
              let
                val {s, scond, amax} = poequ2D a
                val need = scond < 0.1 orelse amax < FloatConst.safeMin orelse amax > 1.0 / FloatConst.safeMin
              in (need, s) end
          val sVec = I.toRealVector sScale
          val upB = uploToBlas up
        in
          if isC then
            let
              val aSym = Tensor.tabulate TensorDtype.c128 ([n, n], fn [i, j] =>
                let
                  val raw =
                    case up of
                      Lower => if i >= j then Tensor.get (aC128, [i, j]) else cConj (Tensor.get (aC128, [j, i]))
                    | Upper => if i <= j then Tensor.get (aC128, [i, j]) else cConj (Tensor.get (aC128, [j, i]))
                  val z = if i = j then {re = #re raw, im = 0.0} else raw
                in
                  if not doEq then z
                  else let val sc = RealVector.sub (sVec, i) * RealVector.sub (sVec, j) in {re = sc * #re z, im = sc * #im z} end
                end | _ => cZero ())
              val bWork =
                if not doEq then bC128
                else Tensor.tabulate TensorDtype.c128 ([n, nrhs], fn [i, j] =>
                  let val z = Tensor.get (bC128, [i, j]) val sc = RealVector.sub (sVec, i)
                  in {re = sc * #re z, im = sc * #im z} end | _ => cZero ())
              val fac = potrf2DC128 (up, aSym)
              val (tr1, tr2) = case up of Lower => (Blas.NoTrans, Blas.ConjTrans) | Upper => (Blas.ConjTrans, Blas.NoTrans)
              fun solveC v =
                let
                  val bT = I.fromList TensorDtype.c128 ([n, 1], Vector.foldr op :: [] v)
                  val y = Blas.trsm {side = Blas.Left, uplo = upB, trans = tr1, diag = Blas.NonUnit, alpha = cOne ()} (fac, bT)
                  val x = Blas.trsm {side = Blas.Left, uplo = upB, trans = tr2, diag = Blas.NonUnit, alpha = cOne ()} (fac, y)
                in I.toVector x end
              val anorm = Blas.geNorm Blas.MatNormOne aSym
              val ainvNorm = hagerHigham1NormC128 (n, solveC, solveC)
              val rcond = if anorm > 0.0 andalso ainvNorm > 0.0 andalso Real.isFinite ainvNorm
                          then Real.min (1.0, 1.0 / (anorm * ainvNorm)) else 0.0
              val colRes = List.tabulate (nrhs, fn j =>
                let
                  val bj = Vector.tabulate (n, fn i => Tensor.get (bWork, [i, j]))
                  val x0 = solveC bj
                  val (xRef, fe, be) = refineC128Column (n, aSym, bj, x0, solveC, solveC)
                  val xUn =
                    if not doEq then xRef
                    else Vector.tabulate (n, fn i =>
                      let val v = Vector.sub (xRef, i) val si = RealVector.sub (sVec, i)
                      in {re = si * #re v, im = si * #im v} end)
                in (xUn, fe, be) end)
              val solC = Tensor.tabulate TensorDtype.c128 ([n, nrhs], fn [i, j] => Vector.sub (#1 (List.nth (colRes, j)), i) | _ => cZero ())
              val solOut = Tensor.cast dt (if vecMode then I.squeeze (solC, SOME [1]) else solC)
            in
              {solution = solOut, rcond = rcond,
               ferr = I.fromList TensorDtype.f64 ([nrhs], List.map #2 colRes),
               berr = I.fromList TensorDtype.f64 ([nrhs], List.map #3 colRes),
               equilibrated = doEq}
            end
          else
            let
              val aSym = Tensor.tabulate TensorDtype.f64 ([n, n], fn [i, j] =>
                let
                  val v =
                    case up of
                      Lower => if i >= j then Tensor.get (a64, [i, j]) else Tensor.get (a64, [j, i])
                    | Upper => if i <= j then Tensor.get (a64, [i, j]) else Tensor.get (a64, [j, i])
                in
                  if not doEq then v else v * RealVector.sub (sVec, i) * RealVector.sub (sVec, j)
                end | _ => 0.0)
              val bWork =
                if not doEq then b64
                else Tensor.tabulate TensorDtype.f64 ([n, nrhs], fn [i, j] =>
                  Tensor.get (b64, [i, j]) * RealVector.sub (sVec, i) | _ => 0.0)
              val fac = potrf2DF64 (up, aSym)
              val (tr1, tr2) = case up of Lower => (Blas.NoTrans, Blas.Trans) | Upper => (Blas.Trans, Blas.NoTrans)
              fun solveR v =
                let
                  val bT = I.fromRealVector ([n, 1], v)
                  val y = Blas.trsm {side = Blas.Left, uplo = upB, trans = tr1, diag = Blas.NonUnit, alpha = 1.0} (fac, bT)
                  val x = Blas.trsm {side = Blas.Left, uplo = upB, trans = tr2, diag = Blas.NonUnit, alpha = 1.0} (fac, y)
                in I.toRealVector x end
              val anorm = Blas.geNorm Blas.MatNormOne aSym
              val ainvNorm = hagerHigham1NormReal (n, solveR, solveR)
              val rcond = if anorm > 0.0 andalso ainvNorm > 0.0 andalso Real.isFinite ainvNorm
                          then Real.min (1.0, 1.0 / (anorm * ainvNorm)) else 0.0
              val colRes = List.tabulate (nrhs, fn j =>
                let
                  val bj = RealVector.tabulate (n, fn i => Tensor.get (bWork, [i, j]))
                  val x0 = solveR bj
                  val (xRef, fe, be) = refineRealColumn (n, aSym, bj, x0, solveR, solveR)
                  val xUn =
                    if not doEq then xRef
                    else RealVector.tabulate (n, fn i => RealVector.sub (sVec, i) * RealVector.sub (xRef, i))
                in (xUn, fe, be) end)
              val solR = Tensor.tabulate TensorDtype.f64 ([n, nrhs], fn [i, j] => RealVector.sub (#1 (List.nth (colRes, j)), i) | _ => 0.0)
              val solOut = Tensor.cast dt (if vecMode then I.squeeze (solR, SOME [1]) else solR)
            in
              {solution = solOut, rcond = rcond,
               ferr = I.fromList TensorDtype.f64 ([nrhs], List.map #2 colRes),
               berr = I.fromList TensorDtype.f64 ([nrhs], List.map #3 colRes),
               equilibrated = doEq}
            end
        end
    end

  fun sysvx2D (up : uplo, a : 'a Tensor.t, b : 'a Tensor.t) : 'a expert_solve_result =
    let
      val dt = I.dtype a
      val () = checkSupportedFloatOrComplex ("sysvx", dt)
      val () = checkSameDtype ("sysvx", a, b)
      val () = checkFinite ("sysvx", a)
      val () = checkFinite ("sysvx", b)
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "sysvx: expected 2-D matrix a")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "sysvx: matrix a must be square") else ()
      val (vecMode, nrhs, b2) =
        case I.shape b of
          [r] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "sysvx: rhs length mismatch") else (true, 1, I.unsqueeze (b, 1))
        | [r, c] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "sysvx: rhs row mismatch") else (false, c, b)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "sysvx: rhs must be 1-D or 2-D")
    in
      if n = 0 orelse nrhs = 0 then
        {solution = if vecMode then Tensor.zeros dt [n] else Tensor.zeros dt [n, nrhs],
         rcond = 1.0, ferr = Tensor.zeros TensorDtype.f64 [nrhs], berr = Tensor.zeros TensorDtype.f64 [nrhs],
         equilibrated = false}
      else
        let
          val (isC, a64, aC128) = upcastFloatOrComplex a
          val (_, b64, bC128) = upcastFloatOrComplex b2
        in
          if isC then
            let
              val aFull = packedToFull (PackSymmetric, fullToPacked (up, aC128))
              val fac = packedBkFactor2D ("sysvx", false, fullToPacked (up, aC128))
              fun solveOp v = I.toVector (packedBkSolve2D ("sysvx", false, fac, I.fromList TensorDtype.c128 ([n], Vector.foldr op :: [] v)))
              (* For complex symmetric A = A^T, A^H = conj(A) => A^{-H} v = conj(A^{-1} conj(v)) *)
              fun solveAdj v = Vector.map cConj (solveOp (Vector.map cConj v))
              val anorm = Blas.geNorm Blas.MatNormOne aFull
              val ainvNorm = hagerHigham1NormC128 (n, solveOp, solveAdj)
              val rcond = if anorm > 0.0 andalso ainvNorm > 0.0 andalso Real.isFinite ainvNorm
                          then Real.min (1.0, 1.0 / (anorm * ainvNorm)) else 0.0
              val colRes = List.tabulate (nrhs, fn j =>
                let
                  val bj = Vector.tabulate (n, fn i => Tensor.get (bC128, [i, j]))
                  val x0 = solveOp bj
                in refineC128Column (n, aFull, bj, x0, solveOp, solveAdj) end)
              val solC = Tensor.tabulate TensorDtype.c128 ([n, nrhs], fn [i, j] => Vector.sub (#1 (List.nth (colRes, j)), i) | _ => cZero ())
              val solOut = Tensor.cast dt (if vecMode then I.squeeze (solC, SOME [1]) else solC)
            in
              {solution = solOut, rcond = rcond,
               ferr = I.fromList TensorDtype.f64 ([nrhs], List.map #2 colRes),
               berr = I.fromList TensorDtype.f64 ([nrhs], List.map #3 colRes),
               equilibrated = false}
            end
          else
            let
              val aFull = packedToFull (PackSymmetric, fullToPacked (up, a64))
              val fac = packedBkFactor2D ("sysvx", false, fullToPacked (up, a64))
              fun solveOp v = I.toRealVector (packedBkSolve2D ("sysvx", false, fac, I.fromRealVector ([n], v)))
              val anorm = Blas.geNorm Blas.MatNormOne aFull
              val ainvNorm = hagerHigham1NormReal (n, solveOp, solveOp)
              val rcond = if anorm > 0.0 andalso ainvNorm > 0.0 andalso Real.isFinite ainvNorm
                          then Real.min (1.0, 1.0 / (anorm * ainvNorm)) else 0.0
              val colRes = List.tabulate (nrhs, fn j =>
                let
                  val bj = RealVector.tabulate (n, fn i => Tensor.get (b64, [i, j]))
                  val x0 = solveOp bj
                in refineRealColumn (n, aFull, bj, x0, solveOp, solveOp) end)
              val solR = Tensor.tabulate TensorDtype.f64 ([n, nrhs], fn [i, j] => RealVector.sub (#1 (List.nth (colRes, j)), i) | _ => 0.0)
              val solOut = Tensor.cast dt (if vecMode then I.squeeze (solR, SOME [1]) else solR)
            in
              {solution = solOut, rcond = rcond,
               ferr = I.fromList TensorDtype.f64 ([nrhs], List.map #2 colRes),
               berr = I.fromList TensorDtype.f64 ([nrhs], List.map #3 colRes),
               equilibrated = false}
            end
        end
    end

  (* ---- Levinson-Durbin & Trench Toeplitz Solvers (`F04`) ---- *)

  fun solveToeplitz2D (firstCol : 'a Tensor.t, firstRowOpt : 'a Tensor.t option, rhs : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype firstCol
      val () = checkSupportedFloatOrComplex ("solveToeplitz", dt)
      val () = checkSameDtype ("solveToeplitz", firstCol, rhs)
      val () = checkFinite ("solveToeplitz", firstCol)
      val () = checkFinite ("solveToeplitz", rhs)
      val n =
        case I.shape firstCol of
          [len] => len
        | _ => TensorError.fail (TensorError.ShapeMismatch, "solveToeplitz: firstCol must be 1-D")
      val () =
        case firstRowOpt of
          NONE => ()
        | SOME r =>
            (checkSameDtype ("solveToeplitz", firstCol, r);
             checkFinite ("solveToeplitz", r);
             case I.shape r of
               [lr] => if lr <> n then TensorError.fail (TensorError.ShapeMismatch, "solveToeplitz: firstRow length mismatch") else ()
             | _ => TensorError.fail (TensorError.ShapeMismatch, "solveToeplitz: firstRow must be 1-D"))
      val (vecMode, nrhs, b2) =
        case I.shape rhs of
          [r] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "solveToeplitz: rhs length mismatch") else (true, 1, I.unsqueeze (rhs, 1))
        | [r, c] => if r <> n then TensorError.fail (TensorError.ShapeMismatch, "solveToeplitz: rhs row mismatch") else (false, c, rhs)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "solveToeplitz: rhs must be 1-D or 2-D")
      val (isC, c64, cC128) = upcastFloatOrComplex firstCol
      val (_, b64, bC128) = upcastFloatOrComplex b2
    in
      if n = 0 orelse nrhs = 0 then
        if vecMode then Tensor.zeros dt [n] else Tensor.zeros dt [n, nrhs]
      else
        let
          val aArr = Array.tabulate (n, fn i =>
            if isC then Tensor.get (cC128, [i]) else {re = Tensor.get (c64, [i]), im = 0.0})
          val bArr =
            case firstRowOpt of
              NONE => Array.tabulate (n, fn i => if isC then cConj (Array.sub (aArr, i)) else Array.sub (aArr, i))
            | SOME r =>
                let val (_, r64, rC128) = upcastFloatOrComplex r
                in Array.tabulate (n, fn i =>
                     if i = 0 then Array.sub (aArr, 0)
                     else if isC then Tensor.get (rC128, [i]) else {re = Tensor.get (r64, [i]), im = 0.0}) end
          val c0 = Array.sub (aArr, 0)
          val () = if cIsZero c0 then TensorError.fail (TensorError.SingularMatrix, "solveToeplitz: zero diagonal") else ()
          val x = Array.array (n * nrhs, cZero ())
          val () =
            let fun initC col = if col >= nrhs then () else
                  let val rhs0 = if isC then Tensor.get (bC128, [0, col]) else {re = Tensor.get (b64, [0, col]), im = 0.0}
                  in Array.update (x, col, cDiv (rhs0, c0)); initC (col + 1) end
            in initC 0 end
          val g = Array.array (n, cZero ())
          val h = Array.array (n, cZero ())
          val () =
            if n > 1 then
              (Array.update (g, 0, cDiv (Array.sub (bArr, 1), c0));
               Array.update (h, 0, cDiv (Array.sub (aArr, 1), c0)))
            else ()
          fun step k =
            if k >= n then ()
            else
              let
                fun dotG (i, acc) = if i >= k then acc else
                  dotG (i + 1, cAdd (acc, cMul (Array.sub (aArr, k - i), Array.sub (g, i))))
                val den = cSub (c0, dotG (0, cZero ()))
                val () = if cAbs den <= machEps * cAbs c0 * 1.0e~2 orelse cIsZero den then
                           TensorError.fail (TensorError.SingularMatrix, "solveToeplitz: singular leading submatrix at step " ^ Int.toString k)
                         else ()
                fun updCol col = if col >= nrhs then () else
                  let
                    fun dotX (i, acc) = if i >= k then acc else
                      dotX (i + 1, cAdd (acc, cMul (Array.sub (aArr, k - i), Array.sub (x, i * nrhs + col))))
                    val rhsK = if isC then Tensor.get (bC128, [k, col]) else {re = Tensor.get (b64, [k, col]), im = 0.0}
                    val xk = cDiv (cSub (rhsK, dotX (0, cZero ())), den)
                    val () = Array.update (x, k * nrhs + col, xk)
                    fun updI i = if i >= k then () else
                      (Array.update (x, i * nrhs + col, cSub (Array.sub (x, i * nrhs + col), cMul (xk, Array.sub (g, i))));
                       updI (i + 1))
                  in updI 0; updCol (col + 1) end
                val () = updCol 0
                val () =
                  if k + 1 < n then
                    let
                      fun dotH (i, acc) = if i >= k then acc else
                        dotH (i + 1, cAdd (acc, cMul (Array.sub (aArr, k - i), Array.sub (h, i))))
                      fun dotBG (i, acc) = if i >= k then acc else
                        dotBG (i + 1, cAdd (acc, cMul (Array.sub (bArr, i + 1), Array.sub (g, i))))
                      val muH = cDiv (cSub (Array.sub (aArr, k + 1), dotH (0, cZero ())), den)
                      val muG = cDiv (cSub (Array.sub (bArr, k + 1), dotBG (0, cZero ())), den)
                      val gOld = Array.tabulate (k, fn i => Array.sub (g, i))
                      val hOld = Array.tabulate (k, fn i => Array.sub (h, i))
                      fun updGH i = if i >= k then () else
                        (Array.update (h, i, cSub (Array.sub (hOld, i), cMul (muH, Array.sub (gOld, i))));
                         Array.update (g, i + 1, cSub (Array.sub (gOld, i), cMul (muG, Array.sub (hOld, i))));
                         updGH (i + 1))
                    in
                      Array.update (h, k, muH);
                      Array.update (g, 0, muG);
                      updGH 0
                    end
                  else ()
              in
                step (k + 1)
              end
          val () = step 1
          val sol2 =
            if isC then Tensor.cast dt (I.fromList TensorDtype.c128 ([n, nrhs], Array.foldr op :: [] x))
            else Tensor.cast dt (I.fromRealVector ([n, nrhs], RealVector.tabulate (n * nrhs, fn i => #re (Array.sub (x, i)))))
        in
          if vecMode then I.squeeze (sol2, SOME [1]) else sol2
        end
    end

  fun invToeplitz2D (firstCol : 'a Tensor.t, firstRowOpt : 'a Tensor.t option) : 'a Tensor.t =
    let
      val dt = I.dtype firstCol
      val () = checkSupportedFloatOrComplex ("invToeplitz", dt)
      val () = checkFinite ("invToeplitz", firstCol)
      val n =
        case I.shape firstCol of
          [len] => len
        | _ => TensorError.fail (TensorError.ShapeMismatch, "invToeplitz: firstCol must be 1-D")
      val () = checkMatrixLimit ("invToeplitz", n, n)
      val () =
        case firstRowOpt of
          NONE => ()
        | SOME r =>
            (checkSameDtype ("invToeplitz", firstCol, r);
             checkFinite ("invToeplitz", r);
             case I.shape r of
               [lr] => if lr <> n then TensorError.fail (TensorError.ShapeMismatch, "invToeplitz: firstRow length mismatch") else ()
             | _ => TensorError.fail (TensorError.ShapeMismatch, "invToeplitz: firstRow must be 1-D"))
      val (isC, c64, cC128) = upcastFloatOrComplex firstCol
    in
      if n = 0 then Tensor.zeros dt [0, 0]
      else if n = 1 then
        let
          val c0 = if isC then Tensor.get (cC128, [0]) else {re = Tensor.get (c64, [0]), im = 0.0}
          val () = if cIsZero c0 then TensorError.fail (TensorError.SingularMatrix, "invToeplitz: zero diagonal") else ()
          val inv0 = cDiv (cOne (), c0)
        in
          if isC then Tensor.cast dt (I.fromList TensorDtype.c128 ([1, 1], [inv0]))
          else Tensor.cast dt (I.fromRealVector ([1, 1], RealVector.fromList [#re inv0]))
        end
      else
        let
          val aArr = Array.tabulate (n, fn i =>
            if isC then Tensor.get (cC128, [i]) else {re = Tensor.get (c64, [i]), im = 0.0})
          val bArr =
            case firstRowOpt of
              NONE => Array.tabulate (n, fn i => if isC then cConj (Array.sub (aArr, i)) else Array.sub (aArr, i))
            | SOME r =>
                let val (_, r64, rC128) = upcastFloatOrComplex r
                in Array.tabulate (n, fn i =>
                     if i = 0 then Array.sub (aArr, 0)
                     else if isC then Tensor.get (rC128, [i]) else {re = Tensor.get (r64, [i]), im = 0.0}) end
          val c0 = Array.sub (aArr, 0)
          val () = if cIsZero c0 then TensorError.fail (TensorError.SingularMatrix, "invToeplitz: zero diagonal") else ()
          val g = Array.array (n - 1, cZero ())
          val h = Array.array (n - 1, cZero ())
          val () = Array.update (g, 0, cDiv (Array.sub (bArr, 1), c0))
          val () = Array.update (h, 0, cDiv (Array.sub (aArr, 1), c0))
          fun step k =
            if k >= n - 1 then ()
            else
              let
                fun dotG (i, acc) = if i >= k then acc else
                  dotG (i + 1, cAdd (acc, cMul (Array.sub (aArr, k - i), Array.sub (g, i))))
                val den = cSub (c0, dotG (0, cZero ()))
                val () = if cIsZero den then TensorError.fail (TensorError.SingularMatrix, "invToeplitz: singular submatrix") else ()
                fun dotH (i, acc) = if i >= k then acc else
                  dotH (i + 1, cAdd (acc, cMul (Array.sub (aArr, k - i), Array.sub (h, i))))
                fun dotBG (i, acc) = if i >= k then acc else
                  dotBG (i + 1, cAdd (acc, cMul (Array.sub (bArr, i + 1), Array.sub (g, i))))
                val muH = cDiv (cSub (Array.sub (aArr, k + 1), dotH (0, cZero ())), den)
                val muG = cDiv (cSub (Array.sub (bArr, k + 1), dotBG (0, cZero ())), den)
                val gOld = Array.tabulate (k, fn i => Array.sub (g, i))
                val hOld = Array.tabulate (k, fn i => Array.sub (h, i))
                fun updGH i = if i >= k then () else
                  (Array.update (h, i, cSub (Array.sub (hOld, i), cMul (muH, Array.sub (gOld, i))));
                   Array.update (g, i + 1, cSub (Array.sub (gOld, i), cMul (muG, Array.sub (hOld, i))));
                   updGH (i + 1))
              in
                Array.update (h, k, muH);
                Array.update (g, 0, muG);
                updGH 0;
                step (k + 1)
              end
          val () = step 1
          fun dotGFinal (i, acc) = if i >= n - 1 then acc else
            dotGFinal (i + 1, cAdd (acc, cMul (Array.sub (aArr, n - 1 - i), Array.sub (g, i))))
          val gamma = cSub (c0, dotGFinal (0, cZero ()))
          val () = if cIsZero gamma then TensorError.fail (TensorError.SingularMatrix, "invToeplitz: singular Toeplitz matrix") else ()
          val invGamma = cDiv (cOne (), gamma)
          (* Trench O(n^2) Gohberg-Semencul reconstruction *)
          val uTilde = Array.tabulate (n, fn i => if i = 0 then cOne () else cNeg (Array.sub (h, i - 1)))
          val wTilde = Array.tabulate (n, fn i => if i = n - 1 then cOne () else cNeg (Array.sub (g, i)))
          val vTilde = Array.tabulate (n, fn j => Array.sub (wTilde, n - 1 - j))
          val zTilde = Array.tabulate (n, fn j => Array.sub (uTilde, n - 1 - j))
          val out = Array.array (n * n, cZero ())
          fun setB (i, j, v) = Array.update (out, i * n + j, v)
          fun getB (i, j) = Array.sub (out, i * n + j)
          val () =
            let
              fun fillCol0 i = if i >= n then () else (setB (i, 0, cMul (invGamma, Array.sub (uTilde, i))); fillCol0 (i + 1))
              fun fillRow0 j = if j >= n then () else (setB (0, j, cMul (invGamma, Array.sub (vTilde, j))); fillRow0 (j + 1))
              val () = fillCol0 0
              val () = fillRow0 0
              fun loopI i = if i >= n then () else
                let
                  val ui = Array.sub (uTilde, i)
                  val wi1 = Array.sub (wTilde, i - 1)
                  fun loopJ j = if j >= n then () else
                    let
                      val term = cSub (cMul (ui, Array.sub (vTilde, j)), cMul (wi1, Array.sub (zTilde, j - 1)))
                    in
                      setB (i, j, cAdd (getB (i - 1, j - 1), cMul (invGamma, term)));
                      loopJ (j + 1)
                    end
                in loopJ 1; loopI (i + 1) end
            in loopI 1 end
        in
          if isC then Tensor.cast dt (I.fromList TensorDtype.c128 ([n, n], Array.foldr op :: [] out))
          else Tensor.cast dt (I.fromRealVector ([n, n], RealVector.tabulate (n * n, fn i => #re (Array.sub (out, i)))))
        end
    end

  (* ---- Orthogonalization: MGS w/ Kahan-Parlett Reorth & Householder (`F05`) ---- *)

  fun orth2D (method : orth_method, tolOpt : real option, a : 'a Tensor.t) : {q : 'a Tensor.t, rank : int} =
    let
      val dt = I.dtype a
      val () = checkSupportedFloatOrComplex ("orth", dt)
      val () = checkFinite ("orth", a)
      val (m, n) =
        case I.shape a of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "orth: expected 2-D matrix")
      val (isC, a64, aC128) = upcastFloatOrComplex a
      val kMax = Int.min (m, n)
    in
      if kMax = 0 then {q = Tensor.zeros dt [m, 0], rank = 0}
      else
        case method of
          OrthHouseholder =>
            if isC then
              let
                val {q, r, ...} = qrPivoted2DC128 (true, QrReduced, aC128)
                val r00 = cAbs (Tensor.get (r, [0, 0]))
                val tol = case tolOpt of SOME t => t | NONE => Real.fromInt (Int.max (m, n)) * machEps * r00
                fun countR i = if i >= kMax then kMax else if cAbs (Tensor.get (r, [i, i])) > tol then countR (i + 1) else i
                val rk = if Real.== (r00, 0.0) then 0 else countR 0
                val qSub = I.slice (q, [I.All, I.Range {start = SOME 0, stop = SOME rk, step = SOME 1}])
              in {q = Tensor.cast dt qSub, rank = rk} end
            else
              let
                val {q, r, ...} = qrPivoted2DC128 (false, QrReduced, Tensor.cast TensorDtype.c128 a64)
                val r00 = cAbs (Tensor.get (r, [0, 0]))
                val tol = case tolOpt of SOME t => t | NONE => Real.fromInt (Int.max (m, n)) * machEps * r00
                fun countR i = if i >= kMax then kMax else if cAbs (Tensor.get (r, [i, i])) > tol then countR (i + 1) else i
                val rk = if Real.== (r00, 0.0) then 0 else countR 0
                val qSub = Tensor.realPartC128 (I.slice (q, [I.All, I.Range {start = SOME 0, stop = SOME rk, step = SOME 1}]))
              in {q = Tensor.cast dt qSub, rank = rk} end
        | OrthMgsReorth =>
            let
              (* Column-pivoted Modified Gram-Schmidt with Kahan-Parlett reorthogonalization *)
              val cols = Array.tabulate (n, fn j =>
                Array.tabulate (m, fn i =>
                  if isC then Tensor.get (aC128, [i, j]) else {re = Tensor.get (a64, [i, j]), im = 0.0}))
              fun colNorm (v : TensorDtype.complex128 array) : real =
                let
                  fun maxA (i, mx) = if i >= m then mx else maxA (i + 1, Real.max (mx, cAbs (Array.sub (v, i))))
                  val mx = maxA (0, 0.0)
                in
                  if Real.== (mx, 0.0) then 0.0
                  else
                    let fun sumSq (i, acc) = if i >= m then acc else
                              let val r = cAbs (Array.sub (v, i)) / mx in sumSq (i + 1, acc + r * r) end
                    in mx * Math.sqrt (sumSq (0, 0.0)) end
                end
              fun innerProd (u : TensorDtype.complex128 array, v : TensorDtype.complex128 array) : TensorDtype.complex128 =
                let fun lp (i, acc) = if i >= m then acc else
                      lp (i + 1, cAdd (acc, cMul (cConj (Array.sub (u, i)), Array.sub (v, i))))
                in lp (0, cZero ()) end
              val initMaxNorm =
                let fun lp (j, mx) = if j >= n then mx else lp (j + 1, Real.max (mx, colNorm (Array.sub (cols, j))))
                in lp (0, 0.0) end
              val tol = case tolOpt of SOME t => t | NONE => Real.fromInt (Int.max (m, n)) * machEps * initMaxNorm
              val qCols = Array.array (kMax, Array.array (0, cZero ()))
              val used = Array.array (n, false)
              fun step rk =
                if rk >= kMax then rk
                else
                  let
                    fun pickBest (j, bj, bv) =
                      if j >= n then (bj, bv)
                      else if Array.sub (used, j) then pickBest (j + 1, bj, bv)
                      else let val nm = colNorm (Array.sub (cols, j))
                           in if nm > bv then pickBest (j + 1, j, nm) else pickBest (j + 1, bj, bv) end
                    val (bestJ, bestNorm) = pickBest (0, ~1, ~1.0)
                  in
                    if bestJ < 0 orelse bestNorm <= tol then rk
                    else
                      let
                        val () = Array.update (used, bestJ, true)
                        val v = Array.sub (cols, bestJ)
                        (* Two passes of MGS against previously accepted q_0..q_{rk-1} *)
                        fun orthAgainst () =
                          let
                            fun pass k = if k >= rk then () else
                              let
                                val qk = Array.sub (qCols, k)
                                val d = innerProd (qk, v)
                                fun sub i = if i >= m then () else
                                  (Array.update (v, i, cSub (Array.sub (v, i), cMul (d, Array.sub (qk, i)))); sub (i + 1))
                              in sub 0; pass (k + 1) end
                          in pass 0 end
                        val () = orthAgainst ()
                        val () = orthAgainst ()
                        val nrm = colNorm v
                      in
                        if nrm <= tol then step rk
                        else
                          let
                            val qNew = Array.tabulate (m, fn i =>
                              let val z = Array.sub (v, i) in {re = #re z / nrm, im = #im z / nrm} end)
                            val () = Array.update (qCols, rk, qNew)
                            (* Update remaining columns by subtracting projection onto qNew *)
                            fun updRem j = if j >= n then () else
                              if Array.sub (used, j) then updRem (j + 1)
                              else
                                let
                                  val cj = Array.sub (cols, j)
                                  val d = innerProd (qNew, cj)
                                  fun sub i = if i >= m then () else
                                    (Array.update (cj, i, cSub (Array.sub (cj, i), cMul (d, Array.sub (qNew, i)))); sub (i + 1))
                                in sub 0; updRem (j + 1) end
                            val () = updRem 0
                          in
                            step (rk + 1)
                          end
                      end
                  end
              val rk = if Real.== (initMaxNorm, 0.0) then 0 else step 0
              val qOut =
                if isC then
                  Tensor.cast dt (Tensor.tabulate TensorDtype.c128 ([m, rk], fn [i, j] => Array.sub (Array.sub (qCols, j), i) | _ => cZero ()))
                else
                  Tensor.cast dt (Tensor.tabulate TensorDtype.f64 ([m, rk], fn [i, j] => #re (Array.sub (Array.sub (qCols, j), i)) | _ => 0.0))
            in
              {q = qOut, rank = rk}
            end
    end

  (* ---- Cholesky Rank-1 Update & Orthogonal Downdate (`F07`) ---- *)

  fun givens2 (f : real, g : real) : real * real * real =
    if Real.== (g, 0.0) then
      if f >= 0.0 then (1.0, 0.0, f) else (~1.0, 0.0, ~f)
    else if Real.== (f, 0.0) then
      if g >= 0.0 then (0.0, 1.0, g) else (0.0, ~1.0, ~g)
    else
      let
        val r = cHypot (f, g)
      in
        (f / r, g / r, r)
      end

  fun cholUpdate2DF64 (up : uplo, fac : Tensor.f64, x : Tensor.f64) : Tensor.f64 =
    let
      val () = checkFinite ("cholUpdate", fac)
      val () = checkFinite ("cholUpdate", x)
      val (m, n) =
        case I.shape fac of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "cholUpdate: factor must be 2-D")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "cholUpdate: factor must be square") else ()
      val nx =
        case I.shape x of
          [len] => len
        | _ => TensorError.fail (TensorError.ShapeMismatch, "cholUpdate: x must be 1-D")
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, "cholUpdate: x length mismatch") else ()
    in
      if n = 0 then Tensor.zeros TensorDtype.f64 [0, 0]
      else
        let
          (* Work in Upper R form so R^T R = A; if Lower L, R = L^T *)
          val rArr = RealArray.tabulate (n * n, fn idx =>
            let val i = idx div n val j = idx mod n
            in
              if i > j then 0.0
              else case up of Upper => Tensor.get (fac, [i, j]) | Lower => Tensor.get (fac, [j, i])
            end)
          val w = RealArray.tabulate (n, fn i => Tensor.get (x, [i]))
          fun loopK k =
            if k >= n then ()
            else
              let
                val rkk = RealArray.sub (rArr, k * n + k)
                val wk = RealArray.sub (w, k)
                val (cs, sn, rho) = givens2 (rkk, wk)
                val () = RealArray.update (rArr, k * n + k, rho)
                val () = RealArray.update (w, k, 0.0)
                fun loopJ j =
                  if j >= n then ()
                  else
                    let
                      val rkj = RealArray.sub (rArr, k * n + j)
                      val wj = RealArray.sub (w, j)
                    in
                      RealArray.update (rArr, k * n + j, cs * rkj + sn * wj);
                      RealArray.update (w, j, ~sn * rkj + cs * wj);
                      loopJ (j + 1)
                    end
              in
                loopJ (k + 1);
                loopK (k + 1)
              end
          val () = loopK 0
          val rTen = I.fromRealVector ([n, n], RealArray.vector rArr)
        in
          case up of Upper => rTen | Lower => I.permute (rTen, [1, 0])
        end
    end

  fun cholDowndate2DF64 (up : uplo, fac : Tensor.f64, x : Tensor.f64) : Tensor.f64 =
    let
      val () = checkFinite ("cholDowndate", fac)
      val () = checkFinite ("cholDowndate", x)
      val (m, n) =
        case I.shape fac of
          [r, c] => (r, c)
        | _ => TensorError.fail (TensorError.ShapeMismatch, "cholDowndate: factor must be 2-D")
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "cholDowndate: factor must be square") else ()
      val nx =
        case I.shape x of
          [len] => len
        | _ => TensorError.fail (TensorError.ShapeMismatch, "cholDowndate: x must be 1-D")
      val () = if nx <> n then TensorError.fail (TensorError.ShapeMismatch, "cholDowndate: x length mismatch") else ()
    in
      if n = 0 then Tensor.zeros TensorDtype.f64 [0, 0]
      else
        let
          (* Orthogonal LINPACK dchdd algorithm on Upper R *)
          val rArr = RealArray.tabulate (n * n, fn idx =>
            let val i = idx div n val j = idx mod n
            in
              if i > j then 0.0
              else case up of Upper => Tensor.get (fac, [i, j]) | Lower => Tensor.get (fac, [j, i])
            end)
          (* Solve R^T p = x *)
          val p = RealArray.array (n, 0.0)
          val () =
            let
              fun fwd k = if k >= n then () else
                let
                  val rkk = RealArray.sub (rArr, k * n + k)
                  val () = if Real.== (rkk, 0.0) then
                             TensorError.fail (TensorError.NotPositiveDefinite, "cholDowndate: singular Cholesky factor")
                           else ()
                  fun dot (j, acc) = if j >= k then acc else
                    dot (j + 1, acc + RealArray.sub (rArr, j * n + k) * RealArray.sub (p, j))
                  val pk = (Tensor.get (x, [k]) - dot (0, 0.0)) / rkk
                in RealArray.update (p, k, pk); fwd (k + 1) end
            in fwd 0 end
          val pNormSq =
            let fun lp (i, acc) = if i >= n then acc else let val v = RealArray.sub (p, i) in lp (i + 1, acc + v * v) end
            in lp (0, 0.0) end
          val alphaSq = 1.0 - pNormSq
          val () =
            if not (Real.isFinite alphaSq) orelse alphaSq <= 0.0 then
              TensorError.fail (TensorError.NotPositiveDefinite,
                "cholDowndate: downdated matrix is not positive definite")
            else ()
          val alpha0 = Math.sqrt alphaSq
          val z = RealArray.array (n, 0.0)
          fun bwd (k, alpha) =
            if k < 0 then ()
            else
              let
                val pk = RealArray.sub (p, k)
                val rho = cHypot (alpha, pk)
                val cs = alpha / rho
                val sn = pk / rho
                fun loopJ j = if j >= n then () else
                  let
                    val rkj = RealArray.sub (rArr, k * n + j)
                    val zj = RealArray.sub (z, j)
                  in
                    RealArray.update (rArr, k * n + j, cs * rkj - sn * zj);
                    RealArray.update (z, j, sn * rkj + cs * zj);
                    loopJ (j + 1)
                  end
                val () = loopJ k
                (* Ensure positive diagonal *)
                val () =
                  if RealArray.sub (rArr, k * n + k) < 0.0 then
                    let fun flip j = if j >= n then () else (RealArray.update (rArr, k * n + j, ~(RealArray.sub (rArr, k * n + j))); flip (j + 1))
                    in flip k end
                  else ()
              in
                bwd (k - 1, rho)
              end
          val () = bwd (n - 1, alpha0)
          val rTen = I.fromRealVector ([n, n], RealArray.vector rArr)
        in
          case up of Upper => rTen | Lower => I.permute (rTen, [1, 0])
        end
    end

  (* ---- Daniel-Gragg-Kaufman-Stewart QR Rank-1 Update, Col Insert & Col Delete (`F08`) ---- *)

  fun applyGivensRows (rows : int, cols : int, mat : RealArray.array, r1 : int, r2 : int, colStart : int, cs : real, sn : real) : unit =
    let
      fun lp j =
        if j >= cols then ()
        else
          let
            val a = RealArray.sub (mat, r1 * cols + j)
            val b = RealArray.sub (mat, r2 * cols + j)
          in
            RealArray.update (mat, r1 * cols + j, cs * a + sn * b);
            RealArray.update (mat, r2 * cols + j, ~sn * a + cs * b);
            lp (j + 1)
          end
    in lp colStart end

  fun applyGivensCols (rows : int, cols : int, mat : RealArray.array, c1 : int, c2 : int, cs : real, sn : real) : unit =
    let
      fun lp i =
        if i >= rows then ()
        else
          let
            val a = RealArray.sub (mat, i * cols + c1)
            val b = RealArray.sub (mat, i * cols + c2)
          in
            RealArray.update (mat, i * cols + c1, cs * a + sn * b);
            RealArray.update (mat, i * cols + c2, ~sn * a + cs * b);
            lp (i + 1)
          end
    in lp 0 end

  fun qrUpdate2DF64 (q : Tensor.f64, r : Tensor.f64, u : Tensor.f64, v : Tensor.f64)
    : {q : Tensor.f64, r : Tensor.f64} =
    let
      val () = checkFinite ("qrUpdate", q)
      val () = checkFinite ("qrUpdate", r)
      val () = checkFinite ("qrUpdate", u)
      val () = checkFinite ("qrUpdate", v)
      val (m, k) = case I.shape q of [a, b] => (a, b) | _ => TensorError.fail (TensorError.ShapeMismatch, "qrUpdate: q must be 2-D")
      val (kr, n) = case I.shape r of [a, b] => (a, b) | _ => TensorError.fail (TensorError.ShapeMismatch, "qrUpdate: r must be 2-D")
      val nu = case I.shape u of [a] => a | _ => TensorError.fail (TensorError.ShapeMismatch, "qrUpdate: u must be 1-D")
      val nv = case I.shape v of [a] => a | _ => TensorError.fail (TensorError.ShapeMismatch, "qrUpdate: v must be 1-D")
      val () =
        if kr <> k orelse nu <> m orelse nv <> n then
          TensorError.fail (TensorError.ShapeMismatch, "qrUpdate: incompatible dimensions")
        else ()
    in
      if m = 0 orelse n = 0 orelse k = 0 then {q = q, r = r}
      else
        let
          val qVec = I.toRealVector q
          val rVec = I.toRealVector r
          val uVec = I.toRealVector u
          val vVec = I.toRealVector v
          (* Compute w = Q^T u and residual u_perp = u - Q w (2-pass reorth) *)
          val wArr = RealArray.tabulate (k, fn j =>
            let fun dot (i, acc) = if i >= m then acc else dot (i + 1, acc + RealVector.sub (qVec, i * k + j) * RealVector.sub (uVec, i))
            in dot (0, 0.0) end)
          val uPerp = RealArray.tabulate (m, fn i =>
            let fun dot (j, acc) = if j >= k then acc else dot (j + 1, acc + RealVector.sub (qVec, i * k + j) * RealArray.sub (wArr, j))
            in RealVector.sub (uVec, i) - dot (0, 0.0) end)
          val () =
            if k < m then
              let
                fun reorth j = if j >= k then () else
                  let
                    fun dot (i, acc) = if i >= m then acc else dot (i + 1, acc + RealVector.sub (qVec, i * k + j) * RealArray.sub (uPerp, i))
                    val corr = dot (0, 0.0)
                    val () = RealArray.update (wArr, j, RealArray.sub (wArr, j) + corr)
                    fun sub i = if i >= m then () else
                      (RealArray.update (uPerp, i, RealArray.sub (uPerp, i) - corr * RealVector.sub (qVec, i * k + j)); sub (i + 1))
                  in sub 0; reorth (j + 1) end
              in reorth 0 end
            else ()
          val beta =
            let
              fun sq (i, acc) = if i >= m then acc else let val t = RealArray.sub (uPerp, i) in sq (i + 1, acc + t * t) end
            in Math.sqrt (sq (0, 0.0)) end
          val uNorm =
            let
              fun sq (i, acc) = if i >= m then acc else let val t = RealVector.sub (uVec, i) in sq (i + 1, acc + t * t) end
            in Math.sqrt (sq (0, 0.0)) end
          val aug = k < m andalso beta > machEps * uNorm
          val kWork = if aug then k + 1 else k
          val qWork = RealArray.tabulate (m * kWork, fn idx =>
            let val i = idx div kWork val j = idx mod kWork
            in if j < k then RealVector.sub (qVec, i * k + j) else RealArray.sub (uPerp, i) / beta end)
          val rWork = RealArray.tabulate (kWork * n, fn idx =>
            let val i = idx div n val j = idx mod n
            in if i < k then RealVector.sub (rVec, i * n + j) else 0.0 end)
          val wWork = RealArray.tabulate (kWork, fn i => if i < k then RealArray.sub (wArr, i) else beta)
          (* Phase 1: Reduce wWork[kWork-1..1] to zero via Givens (i-1, i) *)
          fun phase1 i =
            if i <= 0 then ()
            else
              let
                val a = RealArray.sub (wWork, i - 1)
                val b = RealArray.sub (wWork, i)
                val () =
                  if Real.abs b > 0.0 then
                    let
                      val (cs, sn, rho) = givens2 (a, b)
                    in
                      RealArray.update (wWork, i - 1, rho);
                      RealArray.update (wWork, i, 0.0);
                      applyGivensRows (kWork, n, rWork, i - 1, i, Int.max (0, i - 1), cs, sn);
                      applyGivensCols (m, kWork, qWork, i - 1, i, cs, sn)
                    end
                  else ()
              in phase1 (i - 1) end
          val () = phase1 (kWork - 1)
          (* Add wWork[0] * v^T to row 0 of R *)
          val w0 = RealArray.sub (wWork, 0)
          val () =
            let fun addR0 j = if j >= n then () else
                  (RealArray.update (rWork, j, RealArray.sub (rWork, j) + w0 * RealVector.sub (vVec, j)); addR0 (j + 1))
            in addR0 0 end
          (* Phase 2: Chase subdiagonal back to upper triangular *)
          val chaseEnd = Int.min (kWork - 1, n)
          fun phase2 i =
            if i >= chaseEnd then ()
            else
              let
                val a = RealArray.sub (rWork, i * n + i)
                val b = RealArray.sub (rWork, (i + 1) * n + i)
                val () =
                  if Real.abs b > 0.0 then
                    let
                      val (cs, sn, rho) = givens2 (a, b)
                    in
                      RealArray.update (rWork, i * n + i, rho);
                      RealArray.update (rWork, (i + 1) * n + i, 0.0);
                      applyGivensRows (kWork, n, rWork, i, i + 1, i + 1, cs, sn);
                      applyGivensCols (m, kWork, qWork, i, i + 1, cs, sn)
                    end
                  else ()
              in phase2 (i + 1) end
          val () = phase2 0
          val qFull = I.fromRealVector ([m, kWork], RealArray.vector qWork)
          val rFull = I.fromRealVector ([kWork, n], RealArray.vector rWork)
        in
          if aug andalso k = n then
            {q = I.slice (qFull, [I.All, I.Range {start = SOME 0, stop = SOME k, step = SOME 1}]),
             r = I.slice (rFull, [I.Range {start = SOME 0, stop = SOME k, step = SOME 1}, I.All])}
          else if aug then
            {q = qFull, r = rFull}
          else
            {q = qFull, r = rFull}
        end
    end

  fun qrInsertCol2DF64 (q : Tensor.f64, r : Tensor.f64, col : int, v : Tensor.f64)
    : {q : Tensor.f64, r : Tensor.f64} =
    let
      val () = checkFinite ("qrInsertCol", q)
      val () = checkFinite ("qrInsertCol", r)
      val () = checkFinite ("qrInsertCol", v)
      val (m, k) = case I.shape q of [a, b] => (a, b) | _ => TensorError.fail (TensorError.ShapeMismatch, "qrInsertCol: q must be 2-D")
      val (kr, n) = case I.shape r of [a, b] => (a, b) | _ => TensorError.fail (TensorError.ShapeMismatch, "qrInsertCol: r must be 2-D")
      val nv = case I.shape v of [a] => a | _ => TensorError.fail (TensorError.ShapeMismatch, "qrInsertCol: v must be 1-D")
      val () =
        if kr <> k orelse nv <> m then TensorError.fail (TensorError.ShapeMismatch, "qrInsertCol: dimension mismatch")
        else if col < 0 orelse col > n then TensorError.fail (TensorError.OutOfBounds, "qrInsertCol: col out of bounds")
        else ()
      val qVec = I.toRealVector q
      val rVec = I.toRealVector r
      val vVec = I.toRealVector v
      val wArr = RealArray.tabulate (k, fn j =>
        let fun dot (i, acc) = if i >= m then acc else dot (i + 1, acc + RealVector.sub (qVec, i * k + j) * RealVector.sub (vVec, i))
        in dot (0, 0.0) end)
      val needAug = k < m
      val (kNew, qNewVec, rNewLast) =
        if not needAug then (k, qVec, 0.0)
        else
          let
            val vp = RealArray.tabulate (m, fn i =>
              let fun dot (j, acc) = if j >= k then acc else dot (j + 1, acc + RealVector.sub (qVec, i * k + j) * RealArray.sub (wArr, j))
              in RealVector.sub (vVec, i) - dot (0, 0.0) end)
            fun reorth j = if j >= k then () else
              let
                fun dot (i, acc) = if i >= m then acc else dot (i + 1, acc + RealVector.sub (qVec, i * k + j) * RealArray.sub (vp, i))
                val c = dot (0, 0.0)
                val () = RealArray.update (wArr, j, RealArray.sub (wArr, j) + c)
                fun sub i = if i >= m then () else (RealArray.update (vp, i, RealArray.sub (vp, i) - c * RealVector.sub (qVec, i * k + j)); sub (i + 1))
              in sub 0; reorth (j + 1) end
            val () = reorth 0
            fun nrm2 arr =
              let fun lp (i, acc) = if i >= m then Math.sqrt acc else let val t = RealArray.sub (arr, i) in lp (i + 1, acc + t * t) end
              in lp (0, 0.0) end
            val beta0 = nrm2 vp
            val (qCol, beta) =
              if beta0 > machEps then
                (RealVector.tabulate (m, fn i => RealArray.sub (vp, i) / beta0), beta0)
              else
                (* Find canonical unit basis vector orthogonal to Q *)
                let
                  fun tryE b =
                    if b >= m then RealVector.tabulate (m, fn _ => 0.0)
                    else
                      let
                        val cand = RealArray.tabulate (m, fn i => if i = b then 1.0 else 0.0)
                        fun proj () =
                          let fun p j = if j >= k then () else
                                let
                                  fun dot (i, acc) = if i >= m then acc else dot (i + 1, acc + RealVector.sub (qVec, i * k + j) * RealArray.sub (cand, i))
                                  val c = dot (0, 0.0)
                                  fun sub i = if i >= m then () else (RealArray.update (cand, i, RealArray.sub (cand, i) - c * RealVector.sub (qVec, i * k + j)); sub (i + 1))
                                in sub 0; p (j + 1) end
                          in p 0; p 0 end
                        val () = proj ()
                        val nn = nrm2 cand
                      in if nn > 0.1 then RealVector.tabulate (m, fn i => RealArray.sub (cand, i) / nn) else tryE (b + 1) end
                in (tryE 0, 0.0) end
            val qAug = RealVector.tabulate (m * (k + 1), fn idx =>
              let val i = idx div (k + 1) val j = idx mod (k + 1)
              in if j < k then RealVector.sub (qVec, i * k + j) else RealVector.sub (qCol, i) end)
          in
            (k + 1, qAug, beta)
          end
      val qWork = RealArray.tabulate (m * kNew, fn i => RealVector.sub (qNewVec, i))
      val nNew = n + 1
      val rWork = RealArray.tabulate (kNew * nNew, fn idx =>
        let
          val i = idx div nNew
          val j = idx mod nNew
        in
          if j < col then if i < k then RealVector.sub (rVec, i * n + j) else 0.0
          else if j = col then if i < k then RealArray.sub (wArr, i) else rNewLast
          else if i < k then RealVector.sub (rVec, i * n + (j - 1)) else 0.0
        end)
      fun zeroCol i =
        if i <= col then ()
        else
          let
            val a = RealArray.sub (rWork, (i - 1) * nNew + col)
            val b = RealArray.sub (rWork, i * nNew + col)
            val () =
              if Real.abs b > 0.0 then
                let
                  val (cs, sn, rho) = givens2 (a, b)
                in
                  RealArray.update (rWork, (i - 1) * nNew + col, rho);
                  RealArray.update (rWork, i * nNew + col, 0.0);
                  applyGivensRows (kNew, nNew, rWork, i - 1, i, col + 1, cs, sn);
                  applyGivensCols (m, kNew, qWork, i - 1, i, cs, sn)
                end
              else ()
          in zeroCol (i - 1) end
      val () = zeroCol (kNew - 1)
    in
      {q = I.fromRealVector ([m, kNew], RealArray.vector qWork),
       r = I.fromRealVector ([kNew, nNew], RealArray.vector rWork)}
    end

  fun qrDeleteCol2DF64 (q : Tensor.f64, r : Tensor.f64, col : int)
    : {q : Tensor.f64, r : Tensor.f64} =
    let
      val () = checkFinite ("qrDeleteCol", q)
      val () = checkFinite ("qrDeleteCol", r)
      val (m, k) = case I.shape q of [a, b] => (a, b) | _ => TensorError.fail (TensorError.ShapeMismatch, "qrDeleteCol: q must be 2-D")
      val (kr, n) = case I.shape r of [a, b] => (a, b) | _ => TensorError.fail (TensorError.ShapeMismatch, "qrDeleteCol: r must be 2-D")
      val () =
        if kr <> k then TensorError.fail (TensorError.ShapeMismatch, "qrDeleteCol: q/r dimension mismatch")
        else if col < 0 orelse col >= n then TensorError.fail (TensorError.OutOfBounds, "qrDeleteCol: col out of bounds")
        else ()
      val qVec = I.toRealVector q
      val rVec = I.toRealVector r
      val nNew = n - 1
      val qWork = RealArray.tabulate (m * k, fn i => RealVector.sub (qVec, i))
      val rWork = RealArray.tabulate (k * nNew, fn idx =>
        let
          val i = idx div nNew
          val j = idx mod nNew
          val srcJ = if j < col then j else j + 1
        in RealVector.sub (rVec, i * n + srcJ) end)
      val chaseEnd = Int.min (k - 1, nNew)
      fun chase i =
        if i >= chaseEnd then ()
        else
          let
            val a = RealArray.sub (rWork, i * nNew + i)
            val b = RealArray.sub (rWork, (i + 1) * nNew + i)
            val () =
              if Real.abs b > 0.0 then
                let
                  val (cs, sn, rho) = givens2 (a, b)
                in
                  RealArray.update (rWork, i * nNew + i, rho);
                  RealArray.update (rWork, (i + 1) * nNew + i, 0.0);
                  applyGivensRows (k, nNew, rWork, i, i + 1, i + 1, cs, sn);
                  applyGivensCols (m, k, qWork, i, i + 1, cs, sn)
                end
              else ()
          in chase (i + 1) end
      val () = chase col
      val qOut = I.fromRealVector ([m, k], RealArray.vector qWork)
      val rOut = I.fromRealVector ([k, nNew], RealArray.vector rWork)
    in
      if k < m andalso k = n then
        {q = I.slice (qOut, [I.All, I.Range {start = SOME 0, stop = SOME nNew, step = SOME 1}]),
         r = I.slice (rOut, [I.Range {start = SOME 0, stop = SOME nNew, step = SOME 1}, I.All])}
      else
        {q = qOut, r = rOut}
    end
end
