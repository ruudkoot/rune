(* Dense real linear algebra backed by unboxed `Tensor.f64` (`lib/tensor`),
   delegating dense operations, BLAS, and LAPACK factorizations/solvers to
   `Tensor`, `Blas`, and `Lapack` (plus closed-form 2x2 SVD and 3x3 determinant
   and SVD) while preserving the `LIN_ALG` exception and tolerance contract. *)

(* Implements: LIN_ALG *)
structure LinAlg :> LIN_ALG =
struct
  type mat = Tensor.f64

  exception SingularMatrix of string
  exception DimensionMismatch of string

  fun translateExn (whereName : string) (ex : exn) : 'a =
    case ex of
      TensorError.TensorError {code, message} =>
        (case code of
           TensorError.SingularMatrix => raise SingularMatrix (whereName ^ ": " ^ message)
         | TensorError.NotPositiveDefinite => raise SingularMatrix (whereName ^ ": " ^ message)
         | TensorError.NotSymmetric => raise SingularMatrix (whereName ^ ": " ^ message)
         | TensorError.NonFiniteInput => raise SingularMatrix (whereName ^ ": " ^ message)
         | TensorError.ConvergenceFailure => raise SingularMatrix (whereName ^ ": " ^ message)
         | TensorError.ShapeMismatch => raise DimensionMismatch (whereName ^ ": " ^ message)
         | TensorError.InvalidShape => raise DimensionMismatch (whereName ^ ": " ^ message)
         | TensorError.BroadcastError => raise DimensionMismatch (whereName ^ ": " ^ message)
         | TensorError.InvalidAxis => raise DimensionMismatch (whereName ^ ": " ^ message)
         | TensorError.OutOfBounds => raise Subscript
         | _ => raise SingularMatrix (whereName ^ ": " ^ message))
    | _ => raise ex

  fun realVecToTensor1D (v : real vector) : Tensor.f64 =
    let
      val n = Vector.length v
      val rv = RealVector.tabulate (n, fn i => Vector.sub (v, i))
    in
      Tensor.fromRealVector ([n], rv)
    end

  fun tensor1DToRealVec (t : Tensor.f64) : real vector =
    let
      val rv = Tensor.toRealVector t
    in
      Vector.tabulate (RealVector.length rv, fn i => RealVector.sub (rv, i))
    end

  fun toTensor (m : mat) : Tensor.f64 = m

  fun fromTensor (t : Tensor.f64) : mat =
    if Tensor.rank t = 2 then t
    else raise DimensionMismatch ("fromTensor: expected rank-2 tensor, got rank " ^ Int.toString (Tensor.rank t))

  fun rows (m : mat) : int = Tensor.dim (m, 0)
  fun cols (m : mat) : int = Tensor.dim (m, 1)

  fun sub (m : mat, i : int, j : int) : real =
    let
      val r = rows m
      val c = cols m
    in
      if i < 0 orelse i >= r orelse j < 0 orelse j >= c then
        raise Subscript
      else
        Tensor.get (m, [i, j])
    end

  fun tabulate (r : int, c : int, f : int * int -> real) : mat =
    if r < 0 orelse c < 0 then
      raise DimensionMismatch "tabulate: negative matrix dimension"
    else
      let
        val rv = RealVector.tabulate (r * c, fn k => f (k div c, k mod c))
      in
        Tensor.fromRealVector ([r, c], rv)
        handle ex => translateExn "tabulate" ex
      end

  fun fromRows (rs : real vector vector) : mat =
    let
      val r = Vector.length rs
    in
      if r = 0 then Tensor.zeros TensorDtype.f64 [0, 0]
      else
        let
          val c = Vector.length (Vector.sub (rs, 0))
          fun check i =
            if i >= r then ()
            else if Vector.length (Vector.sub (rs, i)) <> c then
              raise DimensionMismatch "fromRows: ragged rows"
            else check (i + 1)
          val () = check 1
          val rv = RealVector.tabulate (r * c, fn k =>
            Vector.sub (Vector.sub (rs, k div c), k mod c))
        in
          Tensor.fromRealVector ([r, c], rv)
          handle ex => translateExn "fromRows" ex
        end
    end

  fun identity (n : int) : mat =
    if n < 0 then raise DimensionMismatch "identity: negative dimension"
    else Tensor.identity TensorDtype.f64 n

  fun transpose (m : mat) : mat = Tensor.transpose2d m

  fun matVec (m : mat, v : real vector) : real vector =
    let
      val r = rows m
      val c = cols m
    in
      if Vector.length v <> c then
        raise DimensionMismatch "matVec: incompatible dimensions"
      else if r = 0 orelse c = 0 then
        Vector.tabulate (r, fn _ => 0.0)
      else
        tensor1DToRealVec (Blas.mv (m, realVecToTensor1D v))
        handle ex => translateExn "matVec" ex
    end

  fun matMul (a : mat, b : mat) : mat =
    if cols a <> rows b then
      raise DimensionMismatch "matMul: incompatible dimensions"
    else
      Blas.matmul (a, b)
      handle ex => translateExn "matMul" ex

  (* Explicit full-matrix symmetry and finiteness check because raw Lapack
     only inspects one triangle. *)
  fun checkSymmetry (whereName : string, tol : real, m : mat) : unit =
    let
      val n = rows m
      val v = Tensor.toRealVector m
      fun chk i =
        if i >= n then ()
        else
          let
            val aii = RealVector.sub (v, i * n + i)
            val () =
              if not (Real.isFinite aii) then
                raise SingularMatrix (whereName ^ ": non-finite entry")
              else ()
            fun inner j =
              if j >= n then ()
              else
                let
                  val aij = RealVector.sub (v, i * n + j)
                  val aji = RealVector.sub (v, j * n + i)
                  val scale = Real.max (1.0, Real.abs aij + Real.abs aji)
                in
                  if not (Real.isFinite aij) orelse not (Real.isFinite aji) then
                    raise SingularMatrix (whereName ^ ": non-finite entry")
                  else if Real.abs (aij - aji) > tol * scale then
                    raise SingularMatrix (whereName ^ ": matrix is not symmetric")
                  else inner (j + 1)
                end
          in
            inner (i + 1);
            chk (i + 1)
          end
    in
      chk 0
    end

  (* ---- Partial-pivot LU solve ---- *)

  fun solveLu (a : mat, b : real vector) : real vector =
    let
      val r = rows a
      val c = cols a
    in
      if r <> c orelse Vector.length b <> r then
        raise DimensionMismatch "solveLu: requires square matrix and matching rhs"
      else if r = 0 then
        Vector.fromList []
      else
        let
          val normA =
            Tensor.item (Lapack.matrixNorm Lapack.NormInf a)
            handle ex => translateExn "solveLu" ex
          val () =
            if Real.== (normA, 0.0) then
              raise SingularMatrix "solveLu: zero matrix"
            else ()
          val eps = 1.0e~15 * normA
          val {p, l, u} =
            Lapack.lu a
            handle ex => translateExn "solveLu" ex
          val () =
            let
              fun chk i =
                if i >= r then ()
                else
                  let val uii = Real.abs (sub (u, i, i))
                  in
                    if not (Real.isFinite uii) orelse uii <= eps then
                      raise SingularMatrix "solveLu: singular or numerically singular matrix"
                    else chk (i + 1)
                  end
            in chk 0 end
          val bTen = realVecToTensor1D b
          val bp = Tensor.take {axis = SOME 0} (bTen, p)
          val y =
            Lapack.solveTriangular {uplo = Lapack.Lower, trans = Blas.NoTrans, unitDiag = true} (l, bp)
            handle ex => translateExn "solveLu" ex
          val xTen =
            Lapack.solveTriangular {uplo = Lapack.Upper, trans = Blas.NoTrans, unitDiag = false} (u, y)
            handle ex => translateExn "solveLu" ex
          val xVec = Tensor.toRealVector xTen
          val () =
            if RealVector.all Real.isFinite xVec then ()
            else raise SingularMatrix "solveLu: non-finite solution"
        in
          Vector.tabulate (RealVector.length xVec, fn i => RealVector.sub (xVec, i))
        end
    end

  (* ---- SPD Cholesky factor and solver ---- *)

  fun choleskyFactor (a : mat) : mat =
    let
      val r = rows a
      val c = cols a
    in
      if r <> c then
        raise DimensionMismatch "choleskyFactor: requires square matrix"
      else if r = 0 then
        Tensor.zeros TensorDtype.f64 [0, 0]
      else
        let
          val () = checkSymmetry ("choleskyFactor", 1.0e~10, a)
        in
          Lapack.cholesky {uplo = Lapack.Lower} a
          handle ex => translateExn "choleskyFactor" ex
        end
    end

  fun solveCholesky (a : mat, b : real vector) : real vector =
    let
      val r = rows a
      val c = cols a
    in
      if r <> c orelse Vector.length b <> r then
        raise DimensionMismatch "solveCholesky: requires square matrix and matching rhs"
      else if r = 0 then
        Vector.fromList []
      else
        let
          val l = choleskyFactor a
          val bTen = realVecToTensor1D b
          val xTen =
            Lapack.choleskySolve {uplo = Lapack.Lower} (l, bTen)
            handle ex => translateExn "solveCholesky" ex
        in
          tensor1DToRealVec xTen
        end
    end

  (* ---- Thin Householder QR factorization and least squares ---- *)

  fun qrFactor (a : mat) : {q : mat, r : mat} =
    let
      val m = rows a
      val n = cols a
    in
      if m < n then
        raise DimensionMismatch "qrFactor: requires rows >= cols"
      else if n = 0 then
        {q = Tensor.zeros TensorDtype.f64 [m, 0],
         r = Tensor.zeros TensorDtype.f64 [0, 0]}
      else
        Lapack.qr {mode = Lapack.QrReduced} a
        handle ex => translateExn "qrFactor" ex
    end

  fun leastSquaresQr (a : mat, b : real vector) =
    let
      val m = rows a
      val n = cols a
    in
      if n <= 0 orelse m < n orelse Vector.length b <> m then
        raise DimensionMismatch "leastSquaresQr: requires m >= n >= 1 and matching rhs"
      else
        let
          val bTen = realVecToTensor1D b
          val () =
            if Vector.all Real.isFinite b then ()
            else raise SingularMatrix "leastSquaresQr: non-finite rhs"
          val {q, r} =
            Lapack.qr {mode = Lapack.QrReduced} a
            handle ex => translateExn "leastSquaresQr" ex
          val colNorms = Tensor.norm {kind = Tensor.NormL2, axes = SOME [0], keepdims = false} a
          val normScale = Tensor.item (Tensor.max {axes = NONE, keepdims = false} colNorms)
          val () =
            if not (Real.isFinite normScale) orelse Real.== (normScale, 0.0) then
              raise SingularMatrix "leastSquaresQr: zero design matrix"
            else ()
          val rankTol = 1.0e~14 * normScale
          val () =
            let
              fun chk i =
                if i >= n then ()
                else
                  let val d = Real.abs (sub (r, i, i))
                  in
                    if not (Real.isFinite d) orelse d <= rankTol then
                      raise SingularMatrix "leastSquaresQr: rank-deficient design matrix"
                    else chk (i + 1)
                  end
            in chk 0 end
          val qtB = Blas.mv (Tensor.transpose2d q, bTen)
          val coeffsTen =
            Lapack.solveTriangular {uplo = Lapack.Upper, trans = Blas.NoTrans, unitDiag = false} (r, qtB)
            handle ex => translateExn "leastSquaresQr" ex
          val coeffsVec = Tensor.toRealVector coeffsTen
          val () =
            if RealVector.all Real.isFinite coeffsVec then ()
            else raise SingularMatrix "leastSquaresQr: non-finite solution"
          val fitted = Blas.mv (a, coeffsTen)
          val resTen = Tensor.sub (bTen, fitted)
          val rss = Blas.dot (resTen, resTen)
        in
          {coeffs = tensor1DToRealVec coeffsTen,
           residuals = tensor1DToRealVec resTen,
           rss = rss,
           rMatrix = r}
        end
    end

  (* ---- Exact closed-form 2x2 SVD ---- *)

  val svd2x2 = Lapack.svd2x2

  (* ---- Symmetric n x n eigensolver ---- *)

  fun symEigen (m : mat) =
    let
      val r = rows m
      val c = cols m
    in
      if r <> c then
        raise DimensionMismatch "symEigen: requires square matrix"
      else if r = 0 then
        {values = Vector.fromList [], vectors = identity 0}
      else
        let
          val () = checkSymmetry ("symEigen", 1.0e~9, m)
          val mSym = Tensor.mul (Tensor.scalar TensorDtype.f64 0.5, Tensor.add (m, Tensor.transpose2d m))
          val {values, vectors} =
            Lapack.eigh {uplo = Lapack.Upper} mSym
            handle ex => translateExn "symEigen" ex
        in
          {values = tensor1DToRealVec values, vectors = vectors}
        end
    end

  (* ---- 3x3 determinant ---- *)

  fun det3x3 ((a00, a01, a02) : real * real * real,
              (a10, a11, a12) : real * real * real,
              (a20, a21, a22) : real * real * real) : real =
    a00 * (a11 * a22 - a12 * a21)
    - a01 * (a10 * a22 - a12 * a20)
    + a02 * (a10 * a21 - a11 * a20)

  (* ---- PSD lower-triangular factor (Cholesky fast-path + Spectral-QR fallback) ---- *)

  fun psdLowerFactor (m : mat) : mat =
    let
      val r = rows m
      val c = cols m
    in
      if r <> c then
        raise DimensionMismatch "psdLowerFactor: requires square matrix"
      else if r = 0 then
        identity 0
      else
        let
          val n = r
          val () = checkSymmetry ("psdLowerFactor", 1.0e~9, m)
        in
          if n = 1 then
            tabulate (1, 1, fn _ => Math.sqrt (Real.max (0.0, sub (m, 0, 0))))
          else
            let
              val mSym = Tensor.mul (Tensor.scalar TensorDtype.f64 0.5, Tensor.add (m, Tensor.transpose2d m))
              val diagVec = Tensor.diag (mSym, 0)
              val maxDiag = Tensor.item (Tensor.max {axes = NONE, keepdims = false} (Tensor.abs diagVec))
              val diagScale = Real.max (1.0, maxDiag)
              val minDiagTol = 1.0e~12 * Math.sqrt diagScale
              val reconTol = 1.0e~13 * diagScale
              val fastOpt : mat option =
                (let
                   val lCand = Lapack.cholesky {uplo = Lapack.Lower} mSym
                   val lDiag = Tensor.diag (lCand, 0)
                   val minL = Tensor.item (Tensor.min {axes = NONE, keepdims = false} lDiag)
                 in
                   if minL <= minDiagTol then NONE
                   else
                     let
                       val recon = Blas.matmul (lCand, Tensor.transpose2d lCand)
                       val maxErr = Tensor.item (Tensor.max {axes = NONE, keepdims = false} (Tensor.abs (Tensor.sub (recon, mSym))))
                     in
                       if maxErr < reconTol then SOME lCand else NONE
                     end
                 end)
                handle TensorError.TensorError {code = TensorError.NotPositiveDefinite, ...} => NONE
                     | TensorError.TensorError {code = TensorError.SingularMatrix, ...} => NONE
                     | ex => translateExn "psdLowerFactor" ex
            in
              case fastOpt of
                SOME l => l
              | NONE =>
                  let
                    val {values = valsTen, vectors = vMat} =
                      Lapack.eigh {uplo = Lapack.Upper} mSym
                      handle ex => translateExn "psdLowerFactor" ex
                    val clampedSqrt = Tensor.sqrt (Tensor.maximum (valsTen, Tensor.zeros TensorDtype.f64 [n]))
                    val bt = Tensor.mul (Tensor.unsqueeze (clampedSqrt, 1), Tensor.transpose2d vMat)
                    val {r = rMat, ...} =
                      Lapack.qr {mode = Lapack.QrReduced} bt
                      handle ex => translateExn "psdLowerFactor" ex
                    val rDiag = Tensor.diag (rMat, 0)
                    val rowSign = Tensor.where' (Tensor.lt (rDiag, Tensor.zeros TensorDtype.f64 [n]),
                                                 Tensor.full TensorDtype.f64 ([n], ~1.0),
                                                 Tensor.ones TensorDtype.f64 [n])
                    val rPos = Tensor.mul (Tensor.unsqueeze (rowSign, 1), rMat)
                  in
                    Tensor.tril (Tensor.transpose2d rPos, 0)
                  end
            end
        end
    end

  (* ---- Tridiagonal linear solver ---- *)

  fun solveTridiagonal {lower : real vector, diag : real vector, upper : real vector, rhs : real vector} : real vector =
    let
      val n = Vector.length diag
      val expectedOff = if n <= 1 then 0 else n - 1
      val () =
        if Vector.length rhs <> n
           orelse Vector.length lower <> expectedOff
           orelse Vector.length upper <> expectedOff then
          raise DimensionMismatch "solveTridiagonal: expected length n for diag/rhs and max(0, n - 1) for lower/upper"
        else ()
    in
      if n = 0 then Vector.fromList []
      else
        let
          val () =
            if Real.== (Vector.sub (diag, 0), 0.0) then
              raise SingularMatrix "solveTridiagonal: zero initial diagonal pivot"
            else ()
          val solTen =
            Lapack.solveTridiagonal {
              lower = realVecToTensor1D lower,
              diag = realVecToTensor1D diag,
              upper = realVecToTensor1D upper,
              rhs = realVecToTensor1D rhs
            }
            handle ex => translateExn "solveTridiagonal" ex
          val solVec = Tensor.toRealVector solTen
          val () =
            if RealVector.all Real.isFinite solVec then ()
            else raise SingularMatrix "solveTridiagonal: non-finite solution"
        in
          Vector.tabulate (RealVector.length solVec, fn i => RealVector.sub (solVec, i))
        end
    end

  (* ---- 3x3 Jacobi SVD ---- *)

  fun svd3x3 (m : mat) : {u : mat, s : real * real * real, vt : mat} =
    if rows m <> 3 orelse cols m <> 3 then
      raise DimensionMismatch "svd3x3: requires 3x3 matrix"
    else
      let
        val data = Vector.tabulate (9, fn k => sub (m, k div 3, k mod 3))
        fun checkAll (k, mx) =
          if k >= 9 then mx
          else
            let val v = Vector.sub (data, k)
            in
              if not (Real.isFinite v) then
                raise SingularMatrix "svd3x3: non-finite matrix entry"
              else checkAll (k + 1, Real.max (mx, Real.abs v))
            end
        val scale = checkAll (0, 0.0)
      in
        if Real.== (scale, 0.0) then
          {u = identity 3, s = (0.0, 0.0, 0.0), vt = identity 3}
        else
          let
            val invScale = 1.0 / scale
            val bData = Vector.map (fn x => x * invScale) data
            fun bAt (i, j) = Vector.sub (bData, i * 3 + j)
            val ata = tabulate (3, 3, fn (i, j) =>
              bAt (0, i) * bAt (0, j) + bAt (1, i) * bAt (1, j) + bAt (2, i) * bAt (2, j))
            val {vectors = vEig, ...} = symEigen ata

            fun colVec (mat : mat, j : int) : real * real * real =
              (sub (mat, 0, j), sub (mat, 1, j), sub (mat, 2, j))

            fun dot3 ((x0, y0, z0) : real * real * real, (x1, y1, z1) : real * real * real) : real =
              x0 * x1 + y0 * y1 + z0 * z1

            fun add3 ((x0, y0, z0), (x1, y1, z1)) = (x0 + x1, y0 + y1, z0 + z1)
            fun sub3 ((x0, y0, z0), (x1, y1, z1)) = (x0 - x1, y0 - y1, z0 - z1)
            fun scale3 (s : real, (x, y, z)) = (s * x, s * y, s * z)
            fun norm3 v = Math.sqrt (dot3 (v, v))
            fun cross3 ((x0, y0, z0), (x1, y1, z1)) =
              (y0 * z1 - z0 * y1, z0 * x1 - x0 * z1, x0 * y1 - y0 * x1)

            fun mulB (vx, vy, vz) =
              (bAt (0, 0) * vx + bAt (0, 1) * vy + bAt (0, 2) * vz,
               bAt (1, 0) * vx + bAt (1, 1) * vy + bAt (1, 2) * vz,
               bAt (2, 0) * vx + bAt (2, 1) * vy + bAt (2, 2) * vz)

            fun orthUnit1 (u0 : real * real * real) : real * real * real =
              let
                val (ux, uy, uz) = u0
                val ax = Real.abs ux
                val ay = Real.abs uy
                val az = Real.abs uz
                val e =
                  if ax <= ay andalso ax <= az then (1.0, 0.0, 0.0)
                  else if ay <= az then (0.0, 1.0, 0.0)
                  else (0.0, 0.0, 1.0)
                val w = sub3 (e, scale3 (dot3 (u0, e), u0))
                val nw = norm3 w
              in
                scale3 (1.0 / nw, w)
              end

            val v0 = colVec (vEig, 2)
            val v1 = colVec (vEig, 1)
            val v2 = colVec (vEig, 0)

            val bv0 = mulB v0
            val bv1 = mulB v1
            val bv2 = mulB v2

            val n0 = norm3 bv0
            val u0 =
              if n0 > 0.0 then scale3 (1.0 / n0, bv0)
              else (1.0, 0.0, 0.0)
            val sig0 = Real.max (0.0, dot3 (u0, bv0))

            val w1a = sub3 (bv1, scale3 (dot3 (u0, bv1), u0))
            val nw1a = norm3 w1a
            val u1Raw =
              if nw1a > 1.0e~14 then
                let
                  val u1a = scale3 (1.0 / nw1a, w1a)
                  val w1b = sub3 (u1a, scale3 (dot3 (u0, u1a), u0))
                  val nw1b = norm3 w1b
                in
                  if nw1b > 1.0e~14 then scale3 (1.0 / nw1b, w1b)
                  else orthUnit1 u0
                end
              else
                orthUnit1 u0
            val d1 = dot3 (u1Raw, bv1)
            val (u1, sig1) =
              if d1 < 0.0 then (scale3 (~1.0, u1Raw), ~d1)
              else (u1Raw, d1)

            val c2a = cross3 (u0, u1)
            val c2b = sub3 (c2a, add3 (scale3 (dot3 (u0, c2a), u0), scale3 (dot3 (u1, c2a), u1)))
            val nc2 = norm3 c2b
            val c2 = if nc2 > 0.0 then scale3 (1.0 / nc2, c2b) else cross3 (u0, u1)
            val d2 = dot3 (c2, bv2)
            val (u2, sig2) =
              if d2 < 0.0 then (scale3 (~1.0, c2), ~d2)
              else (c2, d2)

            fun sort3 (a as (sa : real, _, _), b as (sb : real, _, _), c as (sc : real, _, _)) =
              let
                val (a1, b1) = if sa >= sb then (a, b) else (b, a)
                val (b2, c2) = if #1 b1 >= sc then (b1, c) else (c, b1)
                val (a2, b3) = if #1 a1 >= #1 b2 then (a1, b2) else (b2, a1)
              in
                (a2, b3, c2)
              end

            val ((s0', u0', v0'), (s1', u1', v1'), (s2', u2', v2')) =
              sort3 ((sig0, u0, v0), (sig1, u1, v1), (sig2, u2, v2))

            fun colsToMat ((x0, y0, z0), (x1, y1, z1), (x2, y2, z2)) : mat =
              fromRows (Vector.fromList [
                Vector.fromList [x0, x1, x2],
                Vector.fromList [y0, y1, y2],
                Vector.fromList [z0, z1, z2]
              ])

            fun rowsToMat ((x0, x1, x2), (y0, y1, y2), (z0, z1, z2)) : mat =
              fromRows (Vector.fromList [
                Vector.fromList [x0, x1, x2],
                Vector.fromList [y0, y1, y2],
                Vector.fromList [z0, z1, z2]
              ])
          in
            {u = colsToMat (u0', u1', u2'),
             s = (scale * s0', scale * s1', scale * s2'),
             vt = rowsToMat (v0', v1', v2')}
          end
      end
end
