(* Pure-SML dense linear algebra across `F64`, `F32`, `C128`, `C64` with
   batched 3D+ leading-dimension dispatch and pluggable `LAPACK_BACKEND` hooks.

   Implements: LAPACK *)
structure Lapack :> LAPACK =
struct
  structure I = TensorInternal
  structure D = TensorDtypeInternal
  structure C = LapackCore
  structure S = LapackSpectral
  structure Q = LapackQz
  structure F = LapackFunc

  datatype uplo = datatype C.uplo
  datatype qr_mode = datatype C.qr_mode
  datatype svd_mode = datatype C.svd_mode
  datatype svd_algo = datatype C.svd_algo
  datatype gen_eig_type = datatype C.gen_eig_type
  datatype matrix_norm = datatype C.matrix_norm

  type backend = C.backend

  val pureBackend = C.pureBackend
  val currentBackend = C.currentBackend
  val registerBackend = C.registerBackend
  val withBackend = C.withBackend

  (* ---- Batched Helper Adapters ---- *)

  fun solvePrepareB (opName : string, a : 'a Tensor.t, b : 'a Tensor.t)
    : bool * int list * int * int * int * 'a Tensor.t * 'a Tensor.t =
    let
      val () = C.checkSameDtype (opName, a, b)
      val ra = I.rank a
      val rb = I.rank b
      val () =
        if ra < 2 then
          TensorError.fail (TensorError.ShapeMismatch, opName ^ ": matrix a must have rank >= 2")
        else if rb < 1 then
          TensorError.fail (TensorError.ShapeMismatch, opName ^ ": rhs b must have rank >= 1")
        else ()
      val sa = I.shape a
      val m = List.nth (sa, ra - 2)
      val n = List.nth (sa, ra - 1)
      val () =
        if m <> n then
          TensorError.fail (TensorError.ShapeMismatch, opName ^ ": matrix a must be square")
        else ()
      val bVecMode =
        if rb = 1 then true
        else if rb = ra - 1 andalso I.dim (b, rb - 1) = n andalso (rb < 2 orelse I.dim (b, rb - 2) <> n) then true
        else false
      val b2 = if bVecMode then I.unsqueeze (b, rb) else b
      val sb = I.shape b2
      val rb2 = List.length sb
      val () =
        if List.nth (sb, rb2 - 2) <> n then
          TensorError.fail (TensorError.ShapeMismatch,
            opName ^ ": rhs row dimension " ^ Int.toString (List.nth (sb, rb2 - 2))
            ^ " <> matrix size " ^ Int.toString n)
        else ()
      val nrhs = List.nth (sb, rb2 - 1)
      val batchA = List.take (sa, ra - 2)
      val batchB = List.take (sb, rb2 - 2)
      val batchOut = I.broadcastShapes (batchA, batchB)
      val aBr = I.broadcastTo (a, batchOut @ [n, n])
      val bBr = I.broadcastTo (b2, batchOut @ [n, nrhs])
      val bCount = List.foldl op * 1 batchOut
    in
      (bVecMode, batchOut, bCount, n, nrhs,
       I.reshape (aBr, [bCount, n, n]),
       I.reshape (bBr, [bCount, n, nrhs]))
    end

  (* ---- LU, Solve, Inv, Det, Slogdet ---- *)

  fun lu (a : 'a Tensor.t) : {p : Tensor.i64, l : 'a Tensor.t, u : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("lu", dt)
      val () = C.checkFinite ("lu", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("lu", a)
      val k = Int.min (m, n)
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then
        {p = Tensor.zeros TensorDtype.i64 (bShp @ [m]),
         l = Tensor.zeros dt (bShp @ [m, k]),
         u = Tensor.zeros dt (bShp @ [k, n])}
      else
        let
          fun runOne b =
            if isC then
              let val {p, l, u, ...} = C.getrf2DC128 (I.slice (aC128, [I.Idx b]))
              in (p, Tensor.cast dt l, Tensor.cast dt u) end
            else
              let val {p, l, u, ...} = C.getrf2DF64 (I.slice (a64, [I.Idx b]))
              in (p, Tensor.cast dt l, Tensor.cast dt u) end
          val resList = List.tabulate (bCount, runOne)
          val pAll = I.reshape (Tensor.stack {axis = 0} (List.map #1 resList), bShp @ [m])
          val lAll = I.reshape (Tensor.stack {axis = 0} (List.map #2 resList), bShp @ [m, k])
          val uAll = I.reshape (Tensor.stack {axis = 0} (List.map #3 resList), bShp @ [k, n])
        in
          {p = pAll, l = lAll, u = uAll}
        end
    end

  fun solve (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("solve", dt)
      val () = C.checkFinite ("solve", a)
      val () = C.checkFinite ("solve", b)
      val (vecMode, bShp, bCount, n, nrhs, a3, b3) = solvePrepareB ("solve", a, b)
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
      val (_, b64, bC128) = C.upcastFloatOrComplex b3
      val outTail = if vecMode then [n] else [n, nrhs]
      val outShp = bShp @ outTail
    in
      if bCount = 0 then Tensor.zeros dt outShp
      else
        let
          fun runOne idx =
            if isC then
              Tensor.cast dt (C.solve2DC128 (I.slice (aC128, [I.Idx idx]), I.slice (bC128, [I.Idx idx])))
            else
              Tensor.cast dt (C.solve2DF64 (I.slice (a64, [I.Idx idx]), I.slice (b64, [I.Idx idx])))
          val sol3 = Tensor.stack {axis = 0} (List.tabulate (bCount, runOne))
          val sol = I.reshape (sol3, bShp @ [n, nrhs])
        in
          if vecMode then I.squeeze (sol, SOME [List.length bShp + 1]) else sol
        end
    end

  fun inv (a : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("inv", dt)
      val () = C.checkFinite ("inv", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("inv", a)
      val () =
        if m <> n then
          TensorError.fail (TensorError.ShapeMismatch, "inv: matrix must be square")
        else ()
    in
      if bCount = 0 orelse n = 0 then Tensor.zeros dt (bShp @ [n, n])
      else
        let
          val (isC, a64, aC128) = C.upcastFloatOrComplex a3
          val eye64 = Tensor.identity TensorDtype.f64 n
          val eyeC = Tensor.identity TensorDtype.c128 n
          fun runOne idx =
            if isC then Tensor.cast dt (C.solve2DC128 (I.slice (aC128, [I.Idx idx]), eyeC))
            else Tensor.cast dt (C.solve2DF64 (I.slice (a64, [I.Idx idx]), eye64))
          val res3 = Tensor.stack {axis = 0} (List.tabulate (bCount, runOne))
        in
          I.reshape (res3, bShp @ [n, n])
        end
    end

  fun slogdet (a : 'a Tensor.t) : {sign : 'a Tensor.t, logabsdet : Tensor.f64} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("slogdet", dt)
      val () = C.checkFinite ("slogdet", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("slogdet", a)
      val () =
        if m <> n then
          TensorError.fail (TensorError.ShapeMismatch, "slogdet: matrix must be square")
        else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then
        {sign = Tensor.zeros dt bShp, logabsdet = Tensor.zeros TensorDtype.f64 bShp}
      else
        let
          fun oneC idx =
            if n = 0 then ({re = 1.0, im = 0.0}, 0.0)
            else
              let
                val {u, sign = pSign, ...} = C.getrf2DC128 (I.slice (aC128, [I.Idx idx]))
                fun loop (i, sgn, logAcc) =
                  if i >= n then (sgn, logAcc)
                  else
                    let
                      val d = Tensor.get (u, [i, i])
                      val mag = C.cAbs d
                    in
                      if Real.== (mag, 0.0) then (C.cZero (), Real.negInf)
                      else
                        let val unitD = {re = #re d / mag, im = #im d / mag}
                        in loop (i + 1, C.cMul (sgn, unitD), logAcc + Math.ln mag) end
                    end
              in
                loop (0, {re = pSign, im = 0.0}, 0.0)
              end
          fun oneR idx =
            if n = 0 then (1.0, 0.0)
            else
              let
                val {u, sign = pSign, ...} = C.getrf2DF64 (I.slice (a64, [I.Idx idx]))
                fun loop (i, sgn, logAcc) =
                  if i >= n then (sgn, logAcc)
                  else
                    let
                      val d = Tensor.get (u, [i, i])
                      val mag = Real.abs d
                    in
                      if Real.== (mag, 0.0) then (0.0, Real.negInf)
                      else loop (i + 1, if d < 0.0 then ~sgn else sgn, logAcc + Math.ln mag)
                    end
              in
                loop (0, pSign, 0.0)
              end
        in
          if isC then
            let
              val pairs = List.tabulate (bCount, oneC)
              val sgnTen = Tensor.cast dt (I.fromList TensorDtype.c128 (bShp, List.map #1 pairs))
              val ladTen = I.fromList TensorDtype.f64 (bShp, List.map #2 pairs)
            in {sign = sgnTen, logabsdet = ladTen} end
          else
            let
              val pairs = List.tabulate (bCount, oneR)
              val sgnTen = Tensor.cast dt (I.fromList TensorDtype.f64 (bShp, List.map #1 pairs))
              val ladTen = I.fromList TensorDtype.f64 (bShp, List.map #2 pairs)
            in {sign = sgnTen, logabsdet = ladTen} end
        end
    end

  fun det (a : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val {sign, logabsdet} = slogdet a
      val mag = Tensor.exp logabsdet
    in
      if D.isComplex (D.id dt) then
        Tensor.mul (sign, Tensor.cast dt (Tensor.makeComplex128 (mag, Tensor.zerosLike mag)))
      else
        Tensor.mul (sign, Tensor.cast dt mag)
    end

  (* ---- Cholesky & Bunch-Kaufman ---- *)

  fun cholesky {uplo = up : uplo} (a : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("cholesky", dt)
      val () = C.checkFinite ("cholesky", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("cholesky", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "cholesky: matrix must be square") else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then Tensor.zeros dt (bShp @ [n, n])
      else
        let
          fun runOne idx =
            if isC then Tensor.cast dt (C.potrf2DC128 (up, I.slice (aC128, [I.Idx idx])))
            else Tensor.cast dt (C.potrf2DF64 (up, I.slice (a64, [I.Idx idx])))
          val res3 = Tensor.stack {axis = 0} (List.tabulate (bCount, runOne))
        in
          I.reshape (res3, bShp @ [n, n])
        end
    end

  fun choleskySolve {uplo = up : uplo} (factor : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype factor
      val () = C.checkSupportedFloatOrComplex ("choleskySolve", dt)
      val () = C.checkFinite ("choleskySolve", factor)
      val () = C.checkFinite ("choleskySolve", b)
      val (vecMode, bShp, bCount, n, nrhs, f3, b3) = solvePrepareB ("choleskySolve", factor, b)
      val (isC, f64, fC128) = C.upcastFloatOrComplex f3
      val (_, b64, bC128) = C.upcastFloatOrComplex b3
      val outTail = if vecMode then [n] else [n, nrhs]
    in
      if bCount = 0 then Tensor.zeros dt (bShp @ outTail)
      else
        let
          fun runOne idx =
            if isC then
              let
                val fac = I.slice (fC128, [I.Idx idx])
                val rhs = I.slice (bC128, [I.Idx idx])
                val () =
                  let fun chk i = if i >= n then () else
                        if C.cIsZero (Tensor.get (fac, [i, i])) then
                          TensorError.fail (TensorError.SingularMatrix, "choleskySolve: zero diagonal")
                        else chk (i + 1)
                  in chk 0 end
                val (tr1, up1, tr2, up2) =
                  case up of
                    Lower => (Blas.NoTrans, Blas.Lower, Blas.ConjTrans, Blas.Lower)
                  | Upper => (Blas.ConjTrans, Blas.Upper, Blas.NoTrans, Blas.Upper)
                val y = Blas.trsm {side = Blas.Left, uplo = up1, trans = tr1, diag = Blas.NonUnit, alpha = C.cOne ()} (fac, rhs)
              in
                Tensor.cast dt (Blas.trsm {side = Blas.Left, uplo = up2, trans = tr2, diag = Blas.NonUnit, alpha = C.cOne ()} (fac, y))
              end
            else
              let
                val fac = I.slice (f64, [I.Idx idx])
                val rhs = I.slice (b64, [I.Idx idx])
                val () =
                  let fun chk i = if i >= n then () else
                        if Real.== (Tensor.get (fac, [i, i]), 0.0) then
                          TensorError.fail (TensorError.SingularMatrix, "choleskySolve: zero diagonal")
                        else chk (i + 1)
                  in chk 0 end
                val (tr1, up1, tr2, up2) =
                  case up of
                    Lower => (Blas.NoTrans, Blas.Lower, Blas.Trans, Blas.Lower)
                  | Upper => (Blas.Trans, Blas.Upper, Blas.NoTrans, Blas.Upper)
                val y = Blas.trsm {side = Blas.Left, uplo = up1, trans = tr1, diag = Blas.NonUnit, alpha = 1.0} (fac, rhs)
              in
                Tensor.cast dt (Blas.trsm {side = Blas.Left, uplo = up2, trans = tr2, diag = Blas.NonUnit, alpha = 1.0} (fac, y))
              end
          val sol3 = Tensor.stack {axis = 0} (List.tabulate (bCount, runOne))
          val sol = I.reshape (sol3, bShp @ [n, nrhs])
        in
          if vecMode then I.squeeze (sol, SOME [List.length bShp + 1]) else sol
        end
    end

  fun choleskyInv {uplo = up : uplo} (factor : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype factor
      val () = C.checkSupportedFloatOrComplex ("choleskyInv", dt)
      val () = C.checkFinite ("choleskyInv", factor)
      val (bShp, bCount, m, n, f3) = C.batchSplit2D ("choleskyInv", factor)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "choleskyInv: matrix must be square") else ()
    in
      if bCount = 0 orelse n = 0 then Tensor.zeros dt (bShp @ [n, n])
      else
        let
          val eyeN = Tensor.identity dt n
          val res3 = Tensor.stack {axis = 0} (List.tabulate (bCount, fn idx =>
            choleskySolve {uplo = up} (I.slice (f3, [I.Idx idx]), eyeN)))
        in
          I.reshape (res3, bShp @ [n, n])
        end
    end

  fun ldlt {uplo = up : uplo} (a : 'a Tensor.t) : {l : 'a Tensor.t, d : 'a Tensor.t, perm : Tensor.i64} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("ldlt", dt)
      val () = C.checkFinite ("ldlt", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("ldlt", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "ldlt: matrix must be square") else ()
      val isHerm = D.isComplex (D.id dt)
      val aC = Tensor.cast TensorDtype.c128 a3
    in
      if bCount = 0 then
        {l = Tensor.zeros dt (bShp @ [n, n]),
         d = Tensor.zeros dt (bShp @ [n, n]),
         perm = Tensor.zeros TensorDtype.i64 (bShp @ [n])}
      else
        let
          fun runOne idx =
            let
              val {l, d, perm} = C.ldlt2DC128 (isHerm, up, I.slice (aC, [I.Idx idx]))
            in
              (Tensor.cast dt l, Tensor.cast dt d, perm)
            end
          val res = List.tabulate (bCount, runOne)
        in
          {l = I.reshape (Tensor.stack {axis = 0} (List.map #1 res), bShp @ [n, n]),
           d = I.reshape (Tensor.stack {axis = 0} (List.map #2 res), bShp @ [n, n]),
           perm = I.reshape (Tensor.stack {axis = 0} (List.map #3 res), bShp @ [n])}
        end
    end

  (* ---- Triangular, Tridiagonal & Banded Solvers ---- *)

  fun solveTriangular {uplo = up : uplo, trans = tr : Blas.trans, unitDiag : bool}
                      (a : 'a Tensor.t, b : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("solveTriangular", dt)
      val () = C.checkFinite ("solveTriangular", a)
      val () = C.checkFinite ("solveTriangular", b)
      val (vecMode, bShp, bCount, n, nrhs, a3, b3) = solvePrepareB ("solveTriangular", a, b)
      val blasUp = case up of Upper => Blas.Upper | Lower => Blas.Lower
      val blasDiag = if unitDiag then Blas.UnitDiag else Blas.NonUnit
      val fops = case D.fieldOps dt of SOME f => f | NONE => TensorError.fail (TensorError.UnsupportedDtype, "solveTriangular")
      val rops = #ring fops
      val isZero = #isZero fops
      val outTail = if vecMode then [n] else [n, nrhs]
    in
      if bCount = 0 then Tensor.zeros dt (bShp @ outTail)
      else
        let
          fun runOne idx =
            let
              val aSlice = I.slice (a3, [I.Idx idx])
              val bSlice = I.slice (b3, [I.Idx idx])
              val () =
                if not unitDiag then
                  let
                    fun chk i = if i >= n then () else
                          if isZero (Tensor.get (aSlice, [i, i])) then
                            TensorError.fail (TensorError.SingularMatrix, "solveTriangular: zero diagonal at " ^ Int.toString i)
                          else chk (i + 1)
                  in chk 0 end
                else ()
            in
              Blas.trsm {side = Blas.Left, uplo = blasUp, trans = tr, diag = blasDiag, alpha = #one rops} (aSlice, bSlice)
            end
          val sol3 = Tensor.stack {axis = 0} (List.tabulate (bCount, runOne))
          val sol = I.reshape (sol3, bShp @ [n, nrhs])
        in
          if vecMode then I.squeeze (sol, SOME [List.length bShp + 1]) else sol
        end
    end

  fun solveTridiagonal {lower : 'a Tensor.t, diag : 'a Tensor.t, upper : 'a Tensor.t, rhs : 'a Tensor.t} : 'a Tensor.t =
    let
      val dt = I.dtype diag
      val () = C.checkSupportedFloatOrComplex ("solveTridiagonal", dt)
      val () = C.checkSameDtype ("solveTridiagonal", diag, lower)
      val () = C.checkSameDtype ("solveTridiagonal", diag, upper)
      val () = C.checkSameDtype ("solveTridiagonal", diag, rhs)
      val () = C.checkFinite ("solveTridiagonal", lower)
      val () = C.checkFinite ("solveTridiagonal", diag)
      val () = C.checkFinite ("solveTridiagonal", upper)
      val () = C.checkFinite ("solveTridiagonal", rhs)
      val rkD = I.rank diag
      val () = if rkD < 1 then TensorError.fail (TensorError.ShapeMismatch, "solveTridiagonal: diag rank < 1") else ()
      val dShp = I.shape diag
      val n = List.nth (dShp, rkD - 1)
      val expOff = Int.max (0, n - 1)
      val bShp = List.take (dShp, rkD - 1)
      val () =
        if I.shape lower <> bShp @ [expOff] orelse I.shape upper <> bShp @ [expOff] then
          TensorError.fail (TensorError.ShapeMismatch, "solveTridiagonal: lower/upper shape mismatch")
        else ()
      val rkR = I.rank rhs
      val vecMode = rkR = rkD
      val rhs2 = if vecMode then I.unsqueeze (rhs, rkR) else rhs
      val rShp = I.shape rhs2
      val rkR2 = List.length rShp
      val () =
        if rkR2 <> rkD + 1 orelse List.take (rShp, rkD - 1) <> bShp orelse List.nth (rShp, rkD - 1) <> n then
          TensorError.fail (TensorError.ShapeMismatch, "solveTridiagonal: rhs shape mismatch")
        else ()
      val nrhs = List.nth (rShp, rkD)
      val bCount = List.foldl op * 1 bShp
      val outShp = bShp @ (if vecMode then [n] else [n, nrhs])
    in
      if bCount = 0 then Tensor.zeros dt outShp
      else
        let
          val dl3 = Tensor.cast TensorDtype.c128 (I.reshape (lower, [bCount, expOff]))
          val d3 = Tensor.cast TensorDtype.c128 (I.reshape (diag, [bCount, n]))
          val du3 = Tensor.cast TensorDtype.c128 (I.reshape (upper, [bCount, expOff]))
          val r3 = Tensor.cast TensorDtype.c128 (I.reshape (rhs2, [bCount, n, nrhs]))
          val sol3 = Tensor.stack {axis = 0} (List.tabulate (bCount, fn b =>
            Tensor.cast dt (C.solveTridiag2DC128 (I.slice (dl3, [I.Idx b]), I.slice (d3, [I.Idx b]),
                                                  I.slice (du3, [I.Idx b]), I.slice (r3, [I.Idx b])))))
          val sol = I.reshape (sol3, bShp @ [n, nrhs])
        in
          if vecMode then I.squeeze (sol, SOME [rkD]) else sol
        end
    end

  fun solveSpdTridiagonal {diag : 'a Tensor.t, offDiag : 'a Tensor.t, rhs : 'a Tensor.t} : 'a Tensor.t =
    let
      val dt = I.dtype diag
      val () = C.checkSupportedFloatOrComplex ("solveSpdTridiagonal", dt)
      val () = C.checkSameDtype ("solveSpdTridiagonal", diag, offDiag)
      val () = C.checkSameDtype ("solveSpdTridiagonal", diag, rhs)
      val () = C.checkFinite ("solveSpdTridiagonal", diag)
      val () = C.checkFinite ("solveSpdTridiagonal", offDiag)
      val () = C.checkFinite ("solveSpdTridiagonal", rhs)
      val rkD = I.rank diag
      val () = if rkD < 1 then TensorError.fail (TensorError.ShapeMismatch, "solveSpdTridiagonal: diag rank < 1") else ()
      val dShp = I.shape diag
      val n = List.nth (dShp, rkD - 1)
      val expOff = Int.max (0, n - 1)
      val bShp = List.take (dShp, rkD - 1)
      val () =
        if I.shape offDiag <> bShp @ [expOff] then
          TensorError.fail (TensorError.ShapeMismatch, "solveSpdTridiagonal: offDiag shape mismatch")
        else ()
      val rkR = I.rank rhs
      val vecMode = rkR = rkD
      val rhs2 = if vecMode then I.unsqueeze (rhs, rkR) else rhs
      val rShp = I.shape rhs2
      val rkR2 = List.length rShp
      val () =
        if rkR2 <> rkD + 1 orelse List.take (rShp, rkD - 1) <> bShp orelse List.nth (rShp, rkD - 1) <> n then
          TensorError.fail (TensorError.ShapeMismatch, "solveSpdTridiagonal: rhs shape mismatch")
        else ()
      val nrhs = List.nth (rShp, rkD)
      val bCount = List.foldl op * 1 bShp
      val outShp = bShp @ (if vecMode then [n] else [n, nrhs])
    in
      if bCount = 0 then Tensor.zeros dt outShp
      else
        let
          val d3 = Tensor.cast TensorDtype.c128 (I.reshape (diag, [bCount, n]))
          val e3 = Tensor.cast TensorDtype.c128 (I.reshape (offDiag, [bCount, expOff]))
          val r3 = Tensor.cast TensorDtype.c128 (I.reshape (rhs2, [bCount, n, nrhs]))
          val sol3 = Tensor.stack {axis = 0} (List.tabulate (bCount, fn b =>
            Tensor.cast dt (C.solveSpdTridiag2DC128 (I.slice (d3, [I.Idx b]), I.slice (e3, [I.Idx b]),
                                                     I.slice (r3, [I.Idx b])))))
          val sol = I.reshape (sol3, bShp @ [n, nrhs])
        in
          if vecMode then I.squeeze (sol, SOME [rkD]) else sol
        end
    end

  fun solveBanded {kl : int, ku : int, ab : 'a Tensor.t, rhs : 'a Tensor.t} : 'a Tensor.t =
    let
      val () =
        if kl < 0 orelse ku < 0 then
          TensorError.fail (TensorError.InvalidShape, "solveBanded: kl and ku must be non-negative")
        else ()
      val dt = I.dtype ab
      val () = C.checkSupportedFloatOrComplex ("solveBanded", dt)
      val () = C.checkSameDtype ("solveBanded", ab, rhs)
      val () = C.checkFinite ("solveBanded", ab)
      val () = C.checkFinite ("solveBanded", rhs)
      val (bShp, bCount, mAB, n, ab3) = C.batchSplit2D ("solveBanded", ab)
      val () =
        if mAB <> kl + ku + 1 then
          TensorError.fail (TensorError.ShapeMismatch,
            "solveBanded: expected ab rows = kl + ku + 1 = " ^ Int.toString (kl + ku + 1)
            ^ ", got " ^ Int.toString mAB)
        else ()
      val rkA = I.rank ab
      val rkB = I.rank rhs
      val vecMode = rkB = rkA - 1
      val rhs2 = if vecMode then I.unsqueeze (rhs, rkB) else rhs
      val sB = I.shape rhs2
      val rkB2 = List.length sB
      val () =
        if rkB2 <> rkA orelse List.take (sB, rkB2 - 2) <> bShp orelse List.nth (sB, rkB2 - 2) <> n then
          TensorError.fail (TensorError.ShapeMismatch, "solveBanded: rhs shape mismatch")
        else ()
      val nrhs = List.nth (sB, rkB2 - 1)
      val outShp = bShp @ (if vecMode then [n] else [n, nrhs])
    in
      if bCount = 0 then Tensor.zeros dt outShp
      else
        let
          val abC = Tensor.cast TensorDtype.c128 ab3
          val rhsC = Tensor.cast TensorDtype.c128 (I.reshape (rhs2, [bCount, n, nrhs]))
          val sol3 = Tensor.stack {axis = 0} (List.tabulate (bCount, fn b =>
            Tensor.cast dt (C.solveBanded2DC128 (kl, ku, I.slice (abC, [I.Idx b]), I.slice (rhsC, [I.Idx b])))))
          val sol = I.reshape (sol3, bShp @ [n, nrhs])
        in
          if vecMode then I.squeeze (sol, SOME [List.length bShp + 1]) else sol
        end
    end

  (* ---- Orthogonal Factorizations: QR, Pivoted QR, LQ, RQ ---- *)

  fun qr {mode : qr_mode} (a : 'a Tensor.t) : {q : 'a Tensor.t, r : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("qr", dt)
      val () = C.checkFinite ("qr", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("qr", a)
      val k = Int.min (m, n)
      val rRows = case mode of QrComplete => m | _ => k
      val qShp = case mode of QrROnly => [0, 0] | QrComplete => bShp @ [m, m] | QrReduced => bShp @ [m, k]
      val rShp = bShp @ [rRows, n]
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then
        {q = Tensor.zeros dt qShp, r = Tensor.zeros dt rShp}
      else
        let
          fun runOne b =
            if isC then
              let val {q, r} = C.qr2DC128 (mode, I.slice (aC128, [I.Idx b]))
              in (Tensor.cast dt q, Tensor.cast dt r) end
            else
              let val {q, r} = C.qr2DF64 (mode, I.slice (a64, [I.Idx b]))
              in (Tensor.cast dt q, Tensor.cast dt r) end
          val resList = List.tabulate (bCount, runOne)
          val qOut =
            case mode of
              QrROnly => Tensor.zeros dt [0, 0]
            | _ => I.reshape (Tensor.stack {axis = 0} (List.map #1 resList), qShp)
          val rOut = I.reshape (Tensor.stack {axis = 0} (List.map #2 resList), rShp)
        in
          {q = qOut, r = rOut}
        end
    end

  fun qrPivoted {mode : qr_mode} (a : 'a Tensor.t) : {q : 'a Tensor.t, r : 'a Tensor.t, perm : Tensor.i64} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("qrPivoted", dt)
      val () = C.checkFinite ("qrPivoted", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("qrPivoted", a)
      val k = Int.min (m, n)
      val rRows = case mode of QrComplete => m | _ => k
      val qShp = case mode of QrROnly => [0, 0] | QrComplete => bShp @ [m, m] | QrReduced => bShp @ [m, k]
      val rShp = bShp @ [rRows, n]
      val isC = D.isComplex (D.id dt)
      val aC = Tensor.cast TensorDtype.c128 a3
    in
      if bCount = 0 then
        {q = Tensor.zeros dt qShp, r = Tensor.zeros dt rShp, perm = Tensor.zeros TensorDtype.i64 (bShp @ [n])}
      else
        let
          fun runOne b =
            let val {q, r, perm} = C.qrPivoted2DC128 (isC, mode, I.slice (aC, [I.Idx b]))
            in (Tensor.cast dt q, Tensor.cast dt r, perm) end
          val resList = List.tabulate (bCount, runOne)
          val qOut =
            case mode of
              QrROnly => Tensor.zeros dt [0, 0]
            | _ => I.reshape (Tensor.stack {axis = 0} (List.map #1 resList), qShp)
          val rOut = I.reshape (Tensor.stack {axis = 0} (List.map #2 resList), rShp)
          val pOut = I.reshape (Tensor.stack {axis = 0} (List.map #3 resList), bShp @ [n])
        in
          {q = qOut, r = rOut, perm = pOut}
        end
    end

  fun lq {mode : qr_mode} (a : 'a Tensor.t) : {l : 'a Tensor.t, q : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("lq", dt)
      val () = C.checkFinite ("lq", a)
      val ah = Tensor.conj (Tensor.transpose2d a)
      val {q = qt, r = rt} = qr {mode = mode} ah
      val l = Tensor.contiguous (Tensor.conj (Tensor.transpose2d rt))
      val q =
        case mode of
          QrROnly => Tensor.zeros dt [0, 0]
        | _ => Tensor.contiguous (Tensor.conj (Tensor.transpose2d qt))
    in
      {l = l, q = q}
    end

  fun rq {mode : qr_mode} (a : 'a Tensor.t) : {r : 'a Tensor.t, q : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("rq", dt)
      val () = C.checkFinite ("rq", a)
      val rk = I.rank a
      val () = if rk < 2 then TensorError.fail (TensorError.ShapeMismatch, "rq: expected rank >= 2") else ()
      val aRev = Tensor.flip (a, [rk - 2])
      val {l, q = ql} = lq {mode = mode} aRev
      val r = Tensor.contiguous (Tensor.flip (l, [rk - 2, rk - 1]))
      val q =
        case mode of
          QrROnly => Tensor.zeros dt [0, 0]
        | _ => Tensor.contiguous (Tensor.flip (ql, [rk - 2]))
    in
      {r = r, q = q}
    end

  (* ---- SVD, Pseudoinverse, Rank, Condition Number, Matrix Norm & Least Squares ---- *)

  val svd2x2 = S.svd2x2

  fun svd {mode : svd_mode, algo : svd_algo} (a : 'a Tensor.t)
    : {u : 'a Tensor.t, s : Tensor.f64, vh : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("svd", dt)
      val () = C.checkFinite ("svd", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("svd", a)
      val k = Int.min (m, n)
      val uCols = case mode of SvdFull => m | SvdReduced => k
      val vhRows = case mode of SvdFull => n | SvdReduced => k
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then
        {u = Tensor.zeros dt (bShp @ [m, uCols]),
         s = Tensor.zeros TensorDtype.f64 (bShp @ [k]),
         vh = Tensor.zeros dt (bShp @ [vhRows, n])}
      else
        let
          fun runOne b =
            if isC then
              let val {u, s, vh} = S.svd2DC128 (true, mode, algo, I.slice (aC128, [I.Idx b]))
              in (Tensor.cast dt u, s, Tensor.cast dt vh) end
            else
              let val {u, s, vh} = S.svd2DF64 (true, mode, algo, I.slice (a64, [I.Idx b]))
              in (Tensor.cast dt u, s, Tensor.cast dt vh) end
          val resList = List.tabulate (bCount, runOne)
          val uOut = I.reshape (Tensor.stack {axis = 0} (List.map #1 resList), bShp @ [m, uCols])
          val sOut = I.reshape (Tensor.stack {axis = 0} (List.map #2 resList), bShp @ [k])
          val vhOut = I.reshape (Tensor.stack {axis = 0} (List.map #3 resList), bShp @ [vhRows, n])
        in
          {u = uOut, s = sOut, vh = vhOut}
        end
    end

  fun svd3x3 (a : Tensor.f64) : {u : Tensor.f64, s : real * real * real, vt : Tensor.f64} =
    let
      val shp = I.shape a
      val () =
        if shp <> [3, 3] then
          TensorError.fail (TensorError.ShapeMismatch,
            "svd3x3: expected [3, 3] matrix, got ["
            ^ String.concatWith ", " (List.map Int.toString shp) ^ "]")
        else ()
      val () = C.checkFinite ("svd3x3", a)
      val {u, s, vh} = svd {mode = SvdFull, algo = SvdBidiagQr} a
    in
      {u = u, s = (Tensor.get (s, [0]), Tensor.get (s, [1]), Tensor.get (s, [2])), vt = vh}
    end

  fun svdvals (a : 'a Tensor.t) : Tensor.f64 =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("svdvals", dt)
      val () = C.checkFinite ("svdvals", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("svdvals", a)
      val k = Int.min (m, n)
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then Tensor.zeros TensorDtype.f64 (bShp @ [k])
      else
        let
          fun runOne b =
            if isC then #s (S.svd2DC128 (false, SvdReduced, SvdBidiagQr, I.slice (aC128, [I.Idx b])))
            else #s (S.svd2DF64 (false, SvdReduced, SvdBidiagQr, I.slice (a64, [I.Idx b])))
          val resList = List.tabulate (bCount, runOne)
        in
          I.reshape (Tensor.stack {axis = 0} resList, bShp @ [k])
        end
    end

  fun pinv {rcond : real option} (a : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("pinv", dt)
      val () = C.checkFinite ("pinv", a)
      val () =
        case rcond of
          SOME r => if not (Real.isFinite r) then TensorError.fail (TensorError.NonFiniteInput, "pinv: rcond must be finite") else ()
        | NONE => ()
      val eps = S.dtypeEps dt
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("pinv", a)
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then Tensor.zeros dt (bShp @ [n, m])
      else
        let
          fun runOne b =
            if isC then Tensor.cast dt (S.pinv2DC128 (eps, rcond, I.slice (aC128, [I.Idx b])))
            else Tensor.cast dt (S.pinv2DF64 (eps, rcond, I.slice (a64, [I.Idx b])))
        in
          I.reshape (Tensor.stack {axis = 0} (List.tabulate (bCount, runOne)), bShp @ [n, m])
        end
    end

  fun matrixRank {tol : real option} (a : 'a Tensor.t) : Tensor.i64 =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("matrixRank", dt)
      val () = C.checkFinite ("matrixRank", a)
      val () =
        case tol of
          SOME t => if not (Real.isFinite t) then TensorError.fail (TensorError.NonFiniteInput, "matrixRank: tol must be finite") else ()
        | NONE => ()
      val eps = S.dtypeEps dt
      val (bShp, bCount, m, n, _) = C.batchSplit2D ("matrixRank", a)
      val k = Int.min (m, n)
    in
      if bCount = 0 then Tensor.zeros TensorDtype.i64 bShp
      else if k = 0 then Tensor.zeros TensorDtype.i64 bShp
      else
        let
          val sv = I.reshape (svdvals a, [bCount, k])
          fun cntRow b =
            let
              val s1 = I.slice (sv, [I.Idx b])
              val vec = I.toRealVector s1
              val sMax = RealVector.sub (vec, 0)
              val cutoff = case tol of SOME t => t | NONE => sMax * Real.fromInt (Int.max (m, n)) * eps
              fun loop (i, acc) =
                if i >= k then acc
                else
                  let val svI = RealVector.sub (vec, i)
                  in
                    if svI > 0.0 andalso svI > cutoff then loop (i + 1, acc + 1)
                    else loop (i + 1, acc)
                  end
            in
              Int64.fromInt (loop (0, 0))
            end
          val ranks = List.tabulate (bCount, cntRow)
        in
          I.fromList TensorDtype.i64 (bShp, ranks)
        end
    end

  fun matrixNorm (kind : matrix_norm) (a : 'a Tensor.t) : Tensor.f64 =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("matrixNorm", dt)
      val () = C.checkFinite ("matrixNorm", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("matrixNorm", a)
      val isC = D.isComplex (D.id dt)
    in
      if bCount = 0 then Tensor.zeros TensorDtype.f64 bShp
      else
        case kind of
          NormFro =>
            if m = 0 orelse n = 0 then Tensor.zeros TensorDtype.f64 bShp
            else Tensor.norm {kind = Tensor.NormFrobenius, axes = SOME [~2, ~1], keepdims = false} a
        | NormOne =>
            if m = 0 orelse n = 0 then Tensor.zeros TensorDtype.f64 bShp
            else
              let
                val absA =
                  if isC then Tensor.absC128 (Tensor.cast TensorDtype.c128 a3)
                  else Tensor.abs (Tensor.cast TensorDtype.f64 a3)
                val colSums = Tensor.sum {axes = SOME [1], keepdims = false} absA
              in
                I.reshape (Tensor.max {axes = SOME [1], keepdims = false} colSums, bShp)
              end
        | NormInf =>
            if m = 0 orelse n = 0 then Tensor.zeros TensorDtype.f64 bShp
            else
              let
                val absA =
                  if isC then Tensor.absC128 (Tensor.cast TensorDtype.c128 a3)
                  else Tensor.abs (Tensor.cast TensorDtype.f64 a3)
                val rowSums = Tensor.sum {axes = SOME [2], keepdims = false} absA
              in
                I.reshape (Tensor.max {axes = SOME [1], keepdims = false} rowSums, bShp)
              end
        | NormTwo =>
            if m = 0 orelse n = 0 then Tensor.zeros TensorDtype.f64 bShp
            else
              let val sv = svdvals a
              in Tensor.max {axes = SOME [~1], keepdims = false} sv end
        | NormNuclear =>
            if m = 0 orelse n = 0 then Tensor.zeros TensorDtype.f64 bShp
            else
              let val sv = svdvals a
              in Tensor.sum {axes = SOME [~1], keepdims = false} sv end
    end

  fun cond {norm : matrix_norm} (a : 'a Tensor.t) : Tensor.f64 =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("cond", dt)
      val () = C.checkFinite ("cond", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("cond", a)
      val () =
        if m = 0 orelse n = 0 then
          TensorError.fail (TensorError.InvalidShape, "cond: empty matrix has undefined condition number")
        else ()
    in
      case norm of
        NormTwo =>
          if bCount = 0 then Tensor.zeros TensorDtype.f64 bShp
          else
            let
              val k = Int.min (m, n)
              val sv = I.reshape (svdvals a, [bCount, k])
              fun one b =
                let
                  val v = I.toRealVector (I.slice (sv, [I.Idx b]))
                  val smax = RealVector.sub (v, 0)
                  val smin = RealVector.sub (v, k - 1)
                in
                  if Real.<= (smin, 0.0) then Real.posInf else smax / smin
                end
            in
              I.fromList TensorDtype.f64 (bShp, List.tabulate (bCount, one))
            end
      | _ =>
          let
            val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "cond: matrix must be square for non-spectral norms") else ()
            val (isC, a64, aC128) = C.upcastFloatOrComplex a3
          in
            if bCount = 0 then Tensor.zeros TensorDtype.f64 bShp
            else
              let
                fun scaleF64 (mat : Tensor.f64, mx : real) : Tensor.f64 =
                  if mx < 1.0e~300 then
                    let
                      val up = Tensor.mul (Tensor.scalar TensorDtype.f64 1.0e150, mat)
                    in
                      Tensor.mul (Tensor.scalar TensorDtype.f64 (1.0 / (mx * 1.0e150)), up)
                    end
                  else
                    Tensor.mul (Tensor.scalar TensorDtype.f64 (1.0 / mx), mat)
                fun scaleC128 (mat : Tensor.c128, mx : real) : Tensor.c128 =
                  if mx < 1.0e~300 then
                    let
                      val up = Tensor.mul (Tensor.scalar TensorDtype.c128 {re = 1.0e150, im = 0.0}, mat)
                    in
                      Tensor.mul (Tensor.scalar TensorDtype.c128 {re = 1.0 / (mx * 1.0e150), im = 0.0}, up)
                    end
                  else
                    Tensor.mul (Tensor.scalar TensorDtype.c128 {re = 1.0 / mx, im = 0.0}, mat)
                fun one b =
                  if isC then
                    let
                      val mat = I.slice (aC128, [I.Idx b])
                      val mx = Tensor.item (Tensor.max {axes = NONE, keepdims = false} (Tensor.absC128 mat))
                    in
                      if Real.== (mx, 0.0) then Real.posInf
                      else
                        let
                          val matS = scaleC128 (mat, mx)
                          val na = Tensor.item (matrixNorm norm matS)
                        in
                          (na * Tensor.item (matrixNorm norm (inv matS)))
                          handle TensorError.TensorError {code = TensorError.SingularMatrix, ...} => Real.posInf
                        end
                    end
                  else
                    let
                      val mat = I.slice (a64, [I.Idx b])
                      val mx = Tensor.item (Tensor.max {axes = NONE, keepdims = false} (Tensor.abs mat))
                    in
                      if Real.== (mx, 0.0) then Real.posInf
                      else
                        let
                          val matS = scaleF64 (mat, mx)
                          val na = Tensor.item (matrixNorm norm matS)
                        in
                          (na * Tensor.item (matrixNorm norm (inv matS)))
                          handle TensorError.TensorError {code = TensorError.SingularMatrix, ...} => Real.posInf
                        end
                    end
              in
                I.fromList TensorDtype.f64 (bShp, List.tabulate (bCount, one))
              end
          end
    end

  fun lstsqPrepare (a : 'a Tensor.t, b : 'a Tensor.t)
    : bool * int list * int * int * int * int * 'a Tensor.t * 'a Tensor.t =
    let
      val () = C.checkSameDtype ("lstsq", a, b)
      val ra = I.rank a
      val rb = I.rank b
      val () =
        if ra < 2 then TensorError.fail (TensorError.ShapeMismatch, "lstsq: matrix a must have rank >= 2")
        else if rb < 1 then TensorError.fail (TensorError.ShapeMismatch, "lstsq: rhs b must have rank >= 1")
        else ()
      val sa = I.shape a
      val m = List.nth (sa, ra - 2)
      val n = List.nth (sa, ra - 1)
      val bVecMode =
        if rb = 1 then true
        else if rb = ra - 1 andalso I.dim (b, rb - 1) = m andalso (rb < 2 orelse I.dim (b, rb - 2) <> m) then true
        else false
      val b2 = if bVecMode then I.unsqueeze (b, rb) else b
      val sb = I.shape b2
      val rb2 = List.length sb
      val () =
        if List.nth (sb, rb2 - 2) <> m then
          TensorError.fail (TensorError.ShapeMismatch,
            "lstsq: rhs row dimension " ^ Int.toString (List.nth (sb, rb2 - 2)) ^ " <> " ^ Int.toString m)
        else ()
      val nrhs = List.nth (sb, rb2 - 1)
      val batchA = List.take (sa, ra - 2)
      val batchB = List.take (sb, rb2 - 2)
      val batchOut = I.broadcastShapes (batchA, batchB)
      val aBr = I.broadcastTo (a, batchOut @ [m, n])
      val bBr = I.broadcastTo (b2, batchOut @ [m, nrhs])
      val bCount = List.foldl op * 1 batchOut
    in
      (bVecMode, batchOut, bCount, m, n, nrhs,
       I.reshape (aBr, [bCount, m, n]),
       I.reshape (bBr, [bCount, m, nrhs]))
    end

  fun lstsq {rcond : real option} (a : 'a Tensor.t, b : 'a Tensor.t)
    : {solution : 'a Tensor.t, residuals : Tensor.f64, rank : Tensor.i64, singularValues : Tensor.f64} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("lstsq", dt)
      val () = C.checkFinite ("lstsq", a)
      val () = C.checkFinite ("lstsq", b)
      val () =
        case rcond of
          SOME r => if not (Real.isFinite r) then TensorError.fail (TensorError.NonFiniteInput, "lstsq: rcond must be finite") else ()
        | NONE => ()
      val eps = S.dtypeEps dt
      val (vecMode, bShp, bCount, m, n, nrhs, a3, b3) = lstsqPrepare (a, b)
      val k = Int.min (m, n)
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
      val (_, b64, bC128) = C.upcastFloatOrComplex b3
      val solShp = bShp @ (if vecMode then [n] else [n, nrhs])
    in
      if bCount = 0 then
        {solution = Tensor.zeros dt solShp,
         residuals = Tensor.zeros TensorDtype.f64 [0],
         rank = Tensor.zeros TensorDtype.i64 bShp,
         singularValues = Tensor.zeros TensorDtype.f64 (bShp @ [k])}
      else
        let
          fun runOne idx =
            if isC then
              let
                val {solution, residuals, rank, singularValues} =
                  S.lstsq2DC128 (eps, rcond, I.slice (aC128, [I.Idx idx]), I.slice (bC128, [I.Idx idx]))
              in
                (Tensor.cast dt solution, residuals, rank, singularValues)
              end
            else
              let
                val {solution, residuals, rank, singularValues} =
                  S.lstsq2DF64 (eps, rcond, I.slice (a64, [I.Idx idx]), I.slice (b64, [I.Idx idx]))
              in
                (Tensor.cast dt solution, residuals, rank, singularValues)
              end
          val resList = List.tabulate (bCount, runOne)
          val solAll = I.reshape (Tensor.stack {axis = 0} (List.map #1 resList), solShp)
          val rankAll = I.fromList TensorDtype.i64 (bShp, List.map #3 resList)
          val svAll = I.reshape (Tensor.stack {axis = 0} (List.map #4 resList), bShp @ [k])
          val allFullRank = m > n andalso List.all (fn r => Int64.toInt (#3 r) = n) resList
          val resOut =
            if allFullRank andalso nrhs > 0 then
              I.reshape (Tensor.stack {axis = 0} (List.map #2 resList), bShp @ [nrhs])
            else
              Tensor.zeros TensorDtype.f64 [0]
        in
          {solution = solAll, residuals = resOut, rank = rankAll, singularValues = svAll}
        end
    end

  (* ---- Symmetric / Hermitian & Generalized Symmetric EVD ---- *)

  fun eigh {uplo : uplo} (a : 'a Tensor.t) : {values : Tensor.f64, vectors : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("eigh", dt)
      val () = C.checkFinite ("eigh", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("eigh", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "eigh: matrix must be square") else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then
        {values = Tensor.zeros TensorDtype.f64 (bShp @ [n]),
         vectors = Tensor.zeros dt (bShp @ [n, n])}
      else
        let
          fun runOne b =
            if isC then
              let val {values, vectors} = S.eigh2DC128 (true, uplo, I.slice (aC128, [I.Idx b]))
              in (values, Tensor.cast dt vectors) end
            else
              let val {values, vectors} = S.eigh2DF64 (true, uplo, I.slice (a64, [I.Idx b]))
              in (values, Tensor.cast dt vectors) end
          val resList = List.tabulate (bCount, runOne)
        in
          {values = I.reshape (Tensor.stack {axis = 0} (List.map #1 resList), bShp @ [n]),
           vectors = I.reshape (Tensor.stack {axis = 0} (List.map #2 resList), bShp @ [n, n])}
        end
    end

  fun eigvalsh {uplo : uplo} (a : 'a Tensor.t) : Tensor.f64 =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("eigvalsh", dt)
      val () = C.checkFinite ("eigvalsh", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("eigvalsh", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "eigvalsh: matrix must be square") else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then Tensor.zeros TensorDtype.f64 (bShp @ [n])
      else
        let
          fun runOne b =
            if isC then #values (S.eigh2DC128 (false, uplo, I.slice (aC128, [I.Idx b])))
            else #values (S.eigh2DF64 (false, uplo, I.slice (a64, [I.Idx b])))
        in
          I.reshape (Tensor.stack {axis = 0} (List.tabulate (bCount, runOne)), bShp @ [n])
        end
    end

  fun eighGen {uplo : uplo, itype : gen_eig_type} (a : 'a Tensor.t, b : 'a Tensor.t)
    : {values : Tensor.f64, vectors : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("eighGen", dt)
      val () = C.checkSameDtype ("eighGen", a, b)
      val () = C.checkFinite ("eighGen", a)
      val () = C.checkFinite ("eighGen", b)
      val ra = I.rank a
      val rb = I.rank b
      val () = if ra < 2 orelse rb < 2 then TensorError.fail (TensorError.ShapeMismatch, "eighGen: expected rank >= 2") else ()
      val sa = I.shape a
      val sb = I.shape b
      val n = List.nth (sa, ra - 1)
      val () =
        if List.nth (sa, ra - 2) <> n orelse List.nth (sb, rb - 2) <> n orelse List.nth (sb, rb - 1) <> n then
          TensorError.fail (TensorError.ShapeMismatch, "eighGen: matrices must be square of identical size")
        else ()
      val bShp = I.broadcastShapes (List.take (sa, ra - 2), List.take (sb, rb - 2))
      val bCount = List.foldl op * 1 bShp
      val a3 = I.reshape (I.broadcastTo (a, bShp @ [n, n]), [bCount, n, n])
      val b3 = I.reshape (I.broadcastTo (b, bShp @ [n, n]), [bCount, n, n])
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
      val (_, b64, bC128) = C.upcastFloatOrComplex b3
    in
      if bCount = 0 then
        {values = Tensor.zeros TensorDtype.f64 (bShp @ [n]),
         vectors = Tensor.zeros dt (bShp @ [n, n])}
      else
        let
          fun runOne idx =
            if isC then
              let val {values, vectors} = S.eighGen2DC128 (uplo, itype, I.slice (aC128, [I.Idx idx]), I.slice (bC128, [I.Idx idx]))
              in (values, Tensor.cast dt vectors) end
            else
              let val {values, vectors} = S.eighGen2DF64 (uplo, itype, I.slice (a64, [I.Idx idx]), I.slice (b64, [I.Idx idx]))
              in (values, Tensor.cast dt vectors) end
          val resList = List.tabulate (bCount, runOne)
        in
          {values = I.reshape (Tensor.stack {axis = 0} (List.map #1 resList), bShp @ [n]),
           vectors = I.reshape (Tensor.stack {axis = 0} (List.map #2 resList), bShp @ [n, n])}
        end
    end

  (* ---- General Non-Symmetric Schur (`gees`), EVD (`geev`), Generalized QZ (`gges`, `ggev`) ---- *)

  fun schurReal (a : Tensor.f64) : {t : Tensor.f64, z : Tensor.f64, values : Tensor.c128} =
    let
      val () = C.checkFinite ("schurReal", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("schurReal", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "schurReal: matrix must be square") else ()
    in
      if bCount = 0 then
        {t = Tensor.zeros TensorDtype.f64 (bShp @ [n, n]),
         z = Tensor.zeros TensorDtype.f64 (bShp @ [n, n]),
         values = Tensor.zeros TensorDtype.c128 (bShp @ [n])}
      else
        let
          val resList = List.tabulate (bCount, fn b => Q.schurReal2DF64 (I.slice (a3, [I.Idx b])))
        in
          {t = I.reshape (Tensor.stack {axis = 0} (List.map #t resList), bShp @ [n, n]),
           z = I.reshape (Tensor.stack {axis = 0} (List.map #z resList), bShp @ [n, n]),
           values = I.reshape (Tensor.stack {axis = 0} (List.map #values resList), bShp @ [n])}
        end
    end

  fun schurComplex (a : Tensor.c128) : {t : Tensor.c128, z : Tensor.c128, values : Tensor.c128} =
    let
      val () = C.checkFinite ("schurComplex", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("schurComplex", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "schurComplex: matrix must be square") else ()
    in
      if bCount = 0 then
        {t = Tensor.zeros TensorDtype.c128 (bShp @ [n, n]),
         z = Tensor.zeros TensorDtype.c128 (bShp @ [n, n]),
         values = Tensor.zeros TensorDtype.c128 (bShp @ [n])}
      else
        let
          val resList = List.tabulate (bCount, fn b => Q.schurComplex2DC128 (I.slice (a3, [I.Idx b])))
        in
          {t = I.reshape (Tensor.stack {axis = 0} (List.map #t resList), bShp @ [n, n]),
           z = I.reshape (Tensor.stack {axis = 0} (List.map #z resList), bShp @ [n, n]),
           values = I.reshape (Tensor.stack {axis = 0} (List.map #values resList), bShp @ [n])}
        end
    end

  fun schurF32 (a : Tensor.f32) : {t : Tensor.f32, z : Tensor.f32, values : Tensor.c64} =
    let
      val {t, z, values} = schurReal (Tensor.cast TensorDtype.f64 a)
    in
      {t = Tensor.cast TensorDtype.f32 t,
       z = Tensor.cast TensorDtype.f32 z,
       values = Tensor.cast TensorDtype.c64 values}
    end

  fun schurC64 (a : Tensor.c64) : {t : Tensor.c64, z : Tensor.c64, values : Tensor.c64} =
    let
      val {t, z, values} = schurComplex (Tensor.cast TensorDtype.c128 a)
    in
      {t = Tensor.cast TensorDtype.c64 t,
       z = Tensor.cast TensorDtype.c64 z,
       values = Tensor.cast TensorDtype.c64 values}
    end

  fun eig (a : Tensor.f64) : {values : Tensor.c128, vectors : Tensor.c128} =
    let
      val () = C.checkFinite ("eig", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("eig", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "eig: matrix must be square") else ()
    in
      if bCount = 0 then
        {values = Tensor.zeros TensorDtype.c128 (bShp @ [n]),
         vectors = Tensor.zeros TensorDtype.c128 (bShp @ [n, n])}
      else
        let
          val resList = List.tabulate (bCount, fn b => Q.eigReal2DF64 (true, I.slice (a3, [I.Idx b])))
        in
          {values = I.reshape (Tensor.stack {axis = 0} (List.map #values resList), bShp @ [n]),
           vectors = I.reshape (Tensor.stack {axis = 0} (List.map #vectors resList), bShp @ [n, n])}
        end
    end

  fun eigvals (a : Tensor.f64) : Tensor.c128 =
    let
      val () = C.checkFinite ("eigvals", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("eigvals", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "eigvals: matrix must be square") else ()
    in
      if bCount = 0 then Tensor.zeros TensorDtype.c128 (bShp @ [n])
      else
        let
          val resList = List.tabulate (bCount, fn b => #values (Q.eigReal2DF64 (false, I.slice (a3, [I.Idx b]))))
        in
          I.reshape (Tensor.stack {axis = 0} resList, bShp @ [n])
        end
    end

  fun eigComplex (a : Tensor.c128) : {values : Tensor.c128, vectors : Tensor.c128} =
    let
      val () = C.checkFinite ("eigComplex", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("eigComplex", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "eigComplex: matrix must be square") else ()
    in
      if bCount = 0 then
        {values = Tensor.zeros TensorDtype.c128 (bShp @ [n]),
         vectors = Tensor.zeros TensorDtype.c128 (bShp @ [n, n])}
      else
        let
          val resList = List.tabulate (bCount, fn b => Q.eigComplex2DC128 (true, I.slice (a3, [I.Idx b])))
        in
          {values = I.reshape (Tensor.stack {axis = 0} (List.map #values resList), bShp @ [n]),
           vectors = I.reshape (Tensor.stack {axis = 0} (List.map #vectors resList), bShp @ [n, n])}
        end
    end

  fun eigvalsComplex (a : Tensor.c128) : Tensor.c128 =
    let
      val () = C.checkFinite ("eigvalsComplex", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("eigvalsComplex", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "eigvalsComplex: matrix must be square") else ()
    in
      if bCount = 0 then Tensor.zeros TensorDtype.c128 (bShp @ [n])
      else
        let
          val resList = List.tabulate (bCount, fn b => #values (Q.eigComplex2DC128 (false, I.slice (a3, [I.Idx b]))))
        in
          I.reshape (Tensor.stack {axis = 0} resList, bShp @ [n])
        end
    end

  fun eigF32 (a : Tensor.f32) : {values : Tensor.c64, vectors : Tensor.c64} =
    let
      val {values, vectors} = eig (Tensor.cast TensorDtype.f64 a)
    in
      {values = Tensor.cast TensorDtype.c64 values,
       vectors = Tensor.cast TensorDtype.c64 vectors}
    end

  fun eigC64 (a : Tensor.c64) : {values : Tensor.c64, vectors : Tensor.c64} =
    let
      val {values, vectors} = eigComplex (Tensor.cast TensorDtype.c128 a)
    in
      {values = Tensor.cast TensorDtype.c64 values,
       vectors = Tensor.cast TensorDtype.c64 vectors}
    end

  fun preparePencil (opName : string, a : 'a Tensor.t, b : 'a Tensor.t)
    : int list * int * int * 'a Tensor.t * 'a Tensor.t =
    let
      val ra = I.rank a
      val rb = I.rank b
      val () = if ra < 2 orelse rb < 2 then TensorError.fail (TensorError.ShapeMismatch, opName ^ ": expected rank >= 2") else ()
      val sa = I.shape a
      val sb = I.shape b
      val n = List.nth (sa, ra - 1)
      val () =
        if List.nth (sa, ra - 2) <> n orelse List.nth (sb, rb - 2) <> n orelse List.nth (sb, rb - 1) <> n then
          TensorError.fail (TensorError.ShapeMismatch, opName ^ ": matrices must be square of identical size")
        else ()
      val bShp = I.broadcastShapes (List.take (sa, ra - 2), List.take (sb, rb - 2))
      val bCount = List.foldl op * 1 bShp
      val a3 = I.reshape (I.broadcastTo (a, bShp @ [n, n]), [bCount, n, n])
      val b3 = I.reshape (I.broadcastTo (b, bShp @ [n, n]), [bCount, n, n])
    in
      (bShp, bCount, n, a3, b3)
    end

  fun qzReal (a : Tensor.f64, b : Tensor.f64)
    : {aa : Tensor.f64, bb : Tensor.f64, q : Tensor.f64, z : Tensor.f64,
       alpha : Tensor.c128, beta : Tensor.f64} =
    let
      val () = C.checkFinite ("qzReal", a)
      val () = C.checkFinite ("qzReal", b)
      val (bShp, bCount, n, a3, b3) = preparePencil ("qzReal", a, b)
    in
      if bCount = 0 then
        {aa = Tensor.zeros TensorDtype.f64 (bShp @ [n, n]),
         bb = Tensor.zeros TensorDtype.f64 (bShp @ [n, n]),
         q = Tensor.zeros TensorDtype.f64 (bShp @ [n, n]),
         z = Tensor.zeros TensorDtype.f64 (bShp @ [n, n]),
         alpha = Tensor.zeros TensorDtype.c128 (bShp @ [n]),
         beta = Tensor.zeros TensorDtype.f64 (bShp @ [n])}
      else
        let
          val resList = List.tabulate (bCount, fn idx => Q.qzReal2DF64 (true, I.slice (a3, [I.Idx idx]), I.slice (b3, [I.Idx idx])))
        in
          {aa = I.reshape (Tensor.stack {axis = 0} (List.map #aa resList), bShp @ [n, n]),
           bb = I.reshape (Tensor.stack {axis = 0} (List.map #bb resList), bShp @ [n, n]),
           q = I.reshape (Tensor.stack {axis = 0} (List.map #q resList), bShp @ [n, n]),
           z = I.reshape (Tensor.stack {axis = 0} (List.map #z resList), bShp @ [n, n]),
           alpha = I.reshape (Tensor.stack {axis = 0} (List.map #alpha resList), bShp @ [n]),
           beta = I.reshape (Tensor.stack {axis = 0} (List.map #beta resList), bShp @ [n])}
        end
    end

  fun qzComplex (a : Tensor.c128, b : Tensor.c128)
    : {aa : Tensor.c128, bb : Tensor.c128, q : Tensor.c128, z : Tensor.c128,
       alpha : Tensor.c128, beta : Tensor.c128} =
    let
      val () = C.checkFinite ("qzComplex", a)
      val () = C.checkFinite ("qzComplex", b)
      val (bShp, bCount, n, a3, b3) = preparePencil ("qzComplex", a, b)
    in
      if bCount = 0 then
        {aa = Tensor.zeros TensorDtype.c128 (bShp @ [n, n]),
         bb = Tensor.zeros TensorDtype.c128 (bShp @ [n, n]),
         q = Tensor.zeros TensorDtype.c128 (bShp @ [n, n]),
         z = Tensor.zeros TensorDtype.c128 (bShp @ [n, n]),
         alpha = Tensor.zeros TensorDtype.c128 (bShp @ [n]),
         beta = Tensor.zeros TensorDtype.c128 (bShp @ [n])}
      else
        let
          val resList = List.tabulate (bCount, fn idx => Q.qzComplex2DC128 (true, I.slice (a3, [I.Idx idx]), I.slice (b3, [I.Idx idx])))
        in
          {aa = I.reshape (Tensor.stack {axis = 0} (List.map #aa resList), bShp @ [n, n]),
           bb = I.reshape (Tensor.stack {axis = 0} (List.map #bb resList), bShp @ [n, n]),
           q = I.reshape (Tensor.stack {axis = 0} (List.map #q resList), bShp @ [n, n]),
           z = I.reshape (Tensor.stack {axis = 0} (List.map #z resList), bShp @ [n, n]),
           alpha = I.reshape (Tensor.stack {axis = 0} (List.map #alpha resList), bShp @ [n]),
           beta = I.reshape (Tensor.stack {axis = 0} (List.map #beta resList), bShp @ [n])}
        end
    end

  fun eigGen (a : Tensor.f64, b : Tensor.f64)
    : {alpha : Tensor.c128, beta : Tensor.f64, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option} =
    let
      val () = C.checkFinite ("eigGen", a)
      val () = C.checkFinite ("eigGen", b)
      val (bShp, bCount, n, a3, b3) = preparePencil ("eigGen", a, b)
    in
      if bCount = 0 then
        {alpha = Tensor.zeros TensorDtype.c128 (bShp @ [n]),
         beta = Tensor.zeros TensorDtype.f64 (bShp @ [n]),
         rightVectors = Tensor.zeros TensorDtype.c128 (bShp @ [n, n]),
         leftVectors = SOME (Tensor.zeros TensorDtype.c128 (bShp @ [n, n]))}
      else
        let
          val resList = List.tabulate (bCount, fn idx => Q.eigGenReal2DF64 (I.slice (a3, [I.Idx idx]), I.slice (b3, [I.Idx idx])))
          val hasLeft = List.all (fn r => Option.isSome (#leftVectors r)) resList
          val leftOut =
            if hasLeft then
              SOME (I.reshape (Tensor.stack {axis = 0} (List.map (fn r => Option.valOf (#leftVectors r)) resList), bShp @ [n, n]))
            else NONE
        in
          {alpha = I.reshape (Tensor.stack {axis = 0} (List.map #alpha resList), bShp @ [n]),
           beta = I.reshape (Tensor.stack {axis = 0} (List.map #beta resList), bShp @ [n]),
           rightVectors = I.reshape (Tensor.stack {axis = 0} (List.map #rightVectors resList), bShp @ [n, n]),
           leftVectors = leftOut}
        end
    end

  fun eigGenComplex (a : Tensor.c128, b : Tensor.c128)
    : {alpha : Tensor.c128, beta : Tensor.c128, rightVectors : Tensor.c128, leftVectors : Tensor.c128 option} =
    let
      val () = C.checkFinite ("eigGenComplex", a)
      val () = C.checkFinite ("eigGenComplex", b)
      val (bShp, bCount, n, a3, b3) = preparePencil ("eigGenComplex", a, b)
    in
      if bCount = 0 then
        {alpha = Tensor.zeros TensorDtype.c128 (bShp @ [n]),
         beta = Tensor.zeros TensorDtype.c128 (bShp @ [n]),
         rightVectors = Tensor.zeros TensorDtype.c128 (bShp @ [n, n]),
         leftVectors = SOME (Tensor.zeros TensorDtype.c128 (bShp @ [n, n]))}
      else
        let
          val resList = List.tabulate (bCount, fn idx => Q.eigGenComplex2DC128 (I.slice (a3, [I.Idx idx]), I.slice (b3, [I.Idx idx])))
          val hasLeft = List.all (fn r => Option.isSome (#leftVectors r)) resList
          val leftOut =
            if hasLeft then
              SOME (I.reshape (Tensor.stack {axis = 0} (List.map (fn r => Option.valOf (#leftVectors r)) resList), bShp @ [n, n]))
            else NONE
        in
          {alpha = I.reshape (Tensor.stack {axis = 0} (List.map #alpha resList), bShp @ [n]),
           beta = I.reshape (Tensor.stack {axis = 0} (List.map #beta resList), bShp @ [n]),
           rightVectors = I.reshape (Tensor.stack {axis = 0} (List.map #rightVectors resList), bShp @ [n, n]),
           leftVectors = leftOut}
        end
    end

  (* ---- Matrix Functions & Matrix Equations ---- *)

  fun expm (a : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("expm", dt)
      val () = C.checkFinite ("expm", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("expm", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "expm: matrix must be square") else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then Tensor.zeros dt (bShp @ [n, n])
      else
        let
          fun runOne b =
            if isC then Tensor.cast dt (F.expm2DC128 (I.slice (aC128, [I.Idx b])))
            else Tensor.cast dt (F.expm2DF64 (I.slice (a64, [I.Idx b])))
        in
          I.reshape (Tensor.stack {axis = 0} (List.tabulate (bCount, runOne)), bShp @ [n, n])
        end
    end

  fun logm (a : Tensor.c128) : Tensor.c128 =
    let
      val () = C.checkFinite ("logm", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("logm", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "logm: matrix must be square") else ()
    in
      if bCount = 0 then Tensor.zeros TensorDtype.c128 (bShp @ [n, n])
      else
        let
          val resList = List.tabulate (bCount, fn b => F.logm2DC128 (I.slice (a3, [I.Idx b])))
        in
          I.reshape (Tensor.stack {axis = 0} resList, bShp @ [n, n])
        end
    end

  fun logmReal (a : Tensor.f64) : Tensor.c128 =
    logm (Tensor.cast TensorDtype.c128 a)

  fun sqrtm (a : Tensor.c128) : Tensor.c128 =
    let
      val () = C.checkFinite ("sqrtm", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("sqrtm", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "sqrtm: matrix must be square") else ()
    in
      if bCount = 0 then Tensor.zeros TensorDtype.c128 (bShp @ [n, n])
      else
        let
          val resList = List.tabulate (bCount, fn b => F.sqrtm2DC128 (I.slice (a3, [I.Idx b])))
        in
          I.reshape (Tensor.stack {axis = 0} resList, bShp @ [n, n])
        end
    end

  fun sqrtmReal (a : Tensor.f64) : Tensor.c128 =
    sqrtm (Tensor.cast TensorDtype.c128 a)

  fun matrixPower (a : 'a Tensor.t, k : int) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("matrixPower", dt)
      val () = C.checkFinite ("matrixPower", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("matrixPower", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "matrixPower: matrix must be square") else ()
    in
      if bCount = 0 then Tensor.zeros dt (bShp @ [n, n])
      else
        let
          val resList = List.tabulate (bCount, fn b => F.matrixPower2D (I.slice (a3, [I.Idx b]), k))
        in
          I.reshape (Tensor.stack {axis = 0} resList, bShp @ [n, n])
        end
    end

  fun polar {side : Blas.side} (a : 'a Tensor.t) : {u : 'a Tensor.t, p : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("polar", dt)
      val () = C.checkFinite ("polar", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("polar", a)
      val pDim = case side of Blas.Right => n | Blas.Left => m
    in
      if bCount = 0 then
        {u = Tensor.zeros dt (bShp @ [m, n]), p = Tensor.zeros dt (bShp @ [pDim, pDim])}
      else
        let
          val resList = List.tabulate (bCount, fn b => F.polar2D (side, I.slice (a3, [I.Idx b])))
        in
          {u = I.reshape (Tensor.stack {axis = 0} (List.map #u resList), bShp @ [m, n]),
           p = I.reshape (Tensor.stack {axis = 0} (List.map #p resList), bShp @ [pDim, pDim])}
        end
    end

  fun sylvester (a : 'a Tensor.t, b : 'a Tensor.t, c : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("sylvester", dt)
      val () = C.checkSameDtype ("sylvester", a, b)
      val () = C.checkSameDtype ("sylvester", a, c)
      val () = C.checkFinite ("sylvester", a)
      val () = C.checkFinite ("sylvester", b)
      val () = C.checkFinite ("sylvester", c)
      val ra = I.rank a and rb = I.rank b and rc = I.rank c
      val () = if ra < 2 orelse rb < 2 orelse rc < 2 then
                 TensorError.fail (TensorError.ShapeMismatch, "sylvester: expected rank >= 2")
               else ()
      val sa = I.shape a and sb = I.shape b and sc = I.shape c
      val m = List.nth (sa, ra - 1)
      val n = List.nth (sb, rb - 1)
      val () =
        if List.nth (sa, ra - 2) <> m orelse List.nth (sb, rb - 2) <> n
           orelse List.nth (sc, rc - 2) <> m orelse List.nth (sc, rc - 1) <> n then
          TensorError.fail (TensorError.ShapeMismatch, "sylvester: incompatible matrix shapes for AX + XB = C")
        else ()
      val bShp = I.broadcastShapes (I.broadcastShapes (List.take (sa, ra - 2), List.take (sb, rb - 2)), List.take (sc, rc - 2))
      val bCount = List.foldl op * 1 bShp
      val aC = I.reshape (I.broadcastTo (Tensor.cast TensorDtype.c128 a, bShp @ [m, m]), [bCount, m, m])
      val bC = I.reshape (I.broadcastTo (Tensor.cast TensorDtype.c128 b, bShp @ [n, n]), [bCount, n, n])
      val cC = I.reshape (I.broadcastTo (Tensor.cast TensorDtype.c128 c, bShp @ [m, n]), [bCount, m, n])
      val isC = D.isComplex (D.id dt)
    in
      if bCount = 0 then Tensor.zeros dt (bShp @ [m, n])
      else
        let
          fun runOne idx =
            let
              val xc = F.sylvester2DC128 (I.slice (aC, [I.Idx idx]), I.slice (bC, [I.Idx idx]), I.slice (cC, [I.Idx idx]))
            in
              if isC then Tensor.cast dt xc else Tensor.cast dt (Tensor.realPartC128 xc)
            end
        in
          I.reshape (Tensor.stack {axis = 0} (List.tabulate (bCount, runOne)), bShp @ [m, n])
        end
    end

  fun lyapunovContinuous (a : 'a Tensor.t, q : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("lyapunovContinuous", dt)
      val () = C.checkSameDtype ("lyapunovContinuous", a, q)
      val () = C.checkFinite ("lyapunovContinuous", a)
      val () = C.checkFinite ("lyapunovContinuous", q)
      val rkA = I.rank a
      val () =
        if rkA < 2 then
          TensorError.fail (TensorError.ShapeMismatch, "lyapunovContinuous: expected rank >= 2")
        else ()
      val ah = Tensor.conj (Tensor.swapAxes (a, rkA - 2, rkA - 1))
    in
      sylvester (a, ah, q)
    end

  fun lyapunovDiscrete (a : 'a Tensor.t, q : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("lyapunovDiscrete", dt)
      val () = C.checkSameDtype ("lyapunovDiscrete", a, q)
      val () = C.checkFinite ("lyapunovDiscrete", a)
      val () = C.checkFinite ("lyapunovDiscrete", q)
      val (bShp, bCount, n, a3, q3) = preparePencil ("lyapunovDiscrete", a, q)
      val aC = Tensor.cast TensorDtype.c128 a3
      val qC = Tensor.cast TensorDtype.c128 q3
      val isC = D.isComplex (D.id dt)
    in
      if bCount = 0 then Tensor.zeros dt (bShp @ [n, n])
      else
        let
          fun runOne idx =
            let
              val xc = F.lyapunovDiscrete2DC128 (I.slice (aC, [I.Idx idx]), I.slice (qC, [I.Idx idx]))
            in
              if isC then Tensor.cast dt xc else Tensor.cast dt (Tensor.realPartC128 xc)
            end
        in
          I.reshape (Tensor.stack {axis = 0} (List.tabulate (bCount, runOne)), bShp @ [n, n])
        end
    end

  (* ---- Storage Format Conversions (`F01`/`F07`) ---- *)

  datatype pack_kind = datatype C.pack_kind
  type 'a rfp = 'a C.rfp

  fun fullToPacked {uplo = up} a = C.fullToPacked (up, a)
  fun packedToFull {kind} ap = C.packedToFull (kind, ap)
  fun fullToBanded {kl, ku} a = C.fullToBanded (kl, ku, a)
  val bandedToFull = C.bandedToFull
  fun fullToSymBanded {uplo = up, k} a = C.fullToSymBanded (up, k, a)
  fun symBandedToFull {kind} ab = C.symBandedToFull (kind, ab)
  fun fullToRfp {transr, uplo = up} a = C.fullToRfp (transr, up, a)
  fun rfpToFull {kind} rf = C.rfpToFull (kind, rf)

  (* ---- Banded/Packed Factorizations, Equilibration, Refinement, Toeplitz & Updates (`F03`/`F04`/`F05`/`F07`) ---- *)

  type 'a packed_ldlt = 'a C.packed_ldlt
  type 'a expert_solve_result = 'a C.expert_solve_result
  datatype orth_method = datatype C.orth_method

  val pbtrf = C.pbtrf2D
  val pbtrs = C.pbtrs2D
  val bandedSlogdet = C.bandedSlogdet2D
  val bandedSpdSlogdet = C.bandedSpdSlogdet2D
  val pptrf = C.pptrf2D
  val pptrs = C.pptrs2D
  fun sptrf ap = C.packedBkFactor2D ("sptrf", false, ap)
  fun sptrs (fac, rhs) = C.packedBkSolve2D ("sptrs", false, fac, rhs)
  fun hptrf ap = C.packedBkFactor2D ("hptrf", true, ap)
  fun hptrs (fac, rhs) = C.packedBkSolve2D ("hptrs", true, fac, rhs)
  val geequ = C.geequ2D
  val poequ = C.poequ2D
  fun gecon {norm} a = C.gecon2D (norm, a)
  fun pocon {uplo = up} a = C.pocon2D (up, a)
  fun gesvx {equilibrate} (a, b) = C.gesvx2D (equilibrate, a, b)
  fun posvx {uplo = up, equilibrate} (a, b) = C.posvx2D (up, equilibrate, a, b)
  fun sysvx {uplo = up} (a, b) = C.sysvx2D (up, a, b)
  fun solveToeplitz {firstCol, firstRow, rhs} = C.solveToeplitz2D (firstCol, firstRow, rhs)
  fun invToeplitz {firstCol, firstRow} = C.invToeplitz2D (firstCol, firstRow)
  fun orth {method, tol} a = C.orth2D (method, tol, a)
  fun cholUpdate {uplo = up} (fac, x) = C.cholUpdate2DF64 (up, fac, x)
  fun cholDowndate {uplo = up} (fac, x) = C.cholDowndate2DF64 (up, fac, x)
  fun qrUpdate {q, r, u, v} = C.qrUpdate2DF64 (q, r, u, v)
  fun qrInsertCol {q, r, col, v} = C.qrInsertCol2DF64 (q, r, col, v)
  fun qrDeleteCol {q, r, col} = C.qrDeleteCol2DF64 (q, r, col)

  (* ---- Advanced Least Squares, GSVD, Subset/Banded EVD, Ordered Schur/QZ & QEP/PEP (`F02`/`F08`) ---- *)

  datatype eig_range = datatype S.eig_range

  val gqr = S.gqr2D
  val grq = S.grq2D
  fun gglse {a, b, c, d} = S.gglse2D (a, b, c, d)
  fun ggglm {a, b, d} = S.ggglm2D (a, b, d)
  val ggsvd3 = S.ggsvd3_2DF64
  val sbev = S.sbev2D
  fun stevr {range, abstol} {diag, offDiag} = S.stevr2DF64 (range, abstol, diag, offDiag)
  fun syevr {uplo = up, range, abstol} a = S.syevr2D (up, range, abstol, a)
  fun syevx {uplo = up, range, abstol} a = S.syevr2D (up, range, abstol, a)
  fun trsenReal {t, z, select} = Q.trsenReal2DF64 (t, z, select)
  fun trsenComplex {t, z, select} = Q.trsenComplex2DC128 (t, z, select)
  fun tgsenReal {aa, bb, q, z, select} = Q.tgsenReal2DF64 (aa, bb, q, z, select)
  fun tgsenComplex {aa, bb, q, z, select} = Q.tgsenComplex2DC128 (aa, bb, q, z, select)
  val eigBoth = Q.eigBothReal2DF64
  val eigBothComplex = Q.eigBothComplex2DC128
  fun trsnaReal {t, z} = Q.trsnaReal2DF64 (t, z)
  fun trsnaComplex {t, z} = Q.trsnaComplex2DC128 (t, z)
  fun qep {m, c, k} = Q.qep2DF64 (m, c, k)
  val pep = Q.pep2DF64

  (* ---- Extended Matrix Functions, Frechet Derivatives & Algebraic Riccati (`F01`) ---- *)

  fun sinCosm (a : 'a Tensor.t) : {sin : 'a Tensor.t, cos : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("sinCosm", dt)
      val () = C.checkFinite ("sinCosm", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("sinCosm", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "sinCosm: matrix must be square") else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then {sin = Tensor.zeros dt (bShp @ [n, n]), cos = Tensor.zeros dt (bShp @ [n, n])}
      else
        let
          fun runOne b =
            if isC then
              let val {sin, cos} = F.sinCosm2DC128 (I.slice (aC128, [I.Idx b]))
              in (Tensor.cast dt sin, Tensor.cast dt cos) end
            else
              let val {sin, cos} = F.sinCosm2DF64 (I.slice (a64, [I.Idx b]))
              in (Tensor.cast dt sin, Tensor.cast dt cos) end
          val resList = List.tabulate (bCount, runOne)
        in
          {sin = I.reshape (Tensor.stack {axis = 0} (List.map #1 resList), bShp @ [n, n]),
           cos = I.reshape (Tensor.stack {axis = 0} (List.map #2 resList), bShp @ [n, n])}
        end
    end

  fun sinm a = #sin (sinCosm a)
  fun cosm a = #cos (sinCosm a)

  fun sinhCoshm (a : 'a Tensor.t) : {sinh : 'a Tensor.t, cosh : 'a Tensor.t} =
    let
      val dt = I.dtype a
      val () = C.checkSupportedFloatOrComplex ("sinhCoshm", dt)
      val () = C.checkFinite ("sinhCoshm", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("sinhCoshm", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "sinhCoshm: matrix must be square") else ()
      val (isC, a64, aC128) = C.upcastFloatOrComplex a3
    in
      if bCount = 0 then {sinh = Tensor.zeros dt (bShp @ [n, n]), cosh = Tensor.zeros dt (bShp @ [n, n])}
      else
        let
          fun runOne b =
            if isC then
              let val {sinh, cosh} = F.sinhCoshm2DC128 (I.slice (aC128, [I.Idx b]))
              in (Tensor.cast dt sinh, Tensor.cast dt cosh) end
            else
              let val {sinh, cosh} = F.sinhCoshm2DF64 (I.slice (a64, [I.Idx b]))
              in (Tensor.cast dt sinh, Tensor.cast dt cosh) end
          val resList = List.tabulate (bCount, runOne)
        in
          {sinh = I.reshape (Tensor.stack {axis = 0} (List.map #1 resList), bShp @ [n, n]),
           cosh = I.reshape (Tensor.stack {axis = 0} (List.map #2 resList), bShp @ [n, n])}
        end
    end

  fun sinhm a = #sinh (sinhCoshm a)
  fun coshm a = #cosh (sinhCoshm a)

  fun matrixRealPower (a : Tensor.c128, p : real) : Tensor.c128 =
    let
      val () = C.checkFinite ("matrixRealPower", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("matrixRealPower", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "matrixRealPower: matrix must be square") else ()
    in
      if bCount = 0 then Tensor.zeros TensorDtype.c128 (bShp @ [n, n])
      else I.reshape (Tensor.stack {axis = 0} (List.tabulate (bCount, fn b => F.matrixRealPower2DC128 (I.slice (a3, [I.Idx b]), p))), bShp @ [n, n])
    end

  fun matrixRealPowerReal (a : Tensor.f64, p : real) : Tensor.c128 =
    matrixRealPower (Tensor.cast TensorDtype.c128 a, p)

  fun funm {f, deriv} (a : Tensor.c128) : Tensor.c128 =
    let
      val () = C.checkFinite ("funm", a)
      val (bShp, bCount, m, n, a3) = C.batchSplit2D ("funm", a)
      val () = if m <> n then TensorError.fail (TensorError.ShapeMismatch, "funm: matrix must be square") else ()
    in
      if bCount = 0 then Tensor.zeros TensorDtype.c128 (bShp @ [n, n])
      else I.reshape (Tensor.stack {axis = 0} (List.tabulate (bCount, fn b => F.funm2DC128 (f, deriv, I.slice (a3, [I.Idx b])))), bShp @ [n, n])
    end

  fun funmReal spec (a : Tensor.f64) : Tensor.c128 =
    funm spec (Tensor.cast TensorDtype.c128 a)

  fun checkPairSq (opName : string, a : 'a Tensor.t, e : 'a Tensor.t) : unit =
    let
      val () = C.checkFinite (opName, a)
      val () = C.checkFinite (opName, e)
    in
      case (I.shape a, I.shape e) of
        ([r1, c1], [r2, c2]) =>
          if r1 <> c1 orelse r1 <> r2 orelse c1 <> c2 then
            TensorError.fail (TensorError.ShapeMismatch, opName ^ ": a and e must be square matrices of identical size")
          else ()
      | _ => TensorError.fail (TensorError.ShapeMismatch, opName ^ ": a and e must be 2-D square matrices")
    end

  fun expmFrechet (a : Tensor.f64, e : Tensor.f64) =
    (checkPairSq ("expmFrechet", a, e); F.expmFrechet2DF64 (a, e))

  fun expmFrechetComplex (a : Tensor.c128, e : Tensor.c128) =
    (checkPairSq ("expmFrechetComplex", a, e); F.expmFrechet2DC128 (a, e))

  fun logmFrechet (a : Tensor.c128, e : Tensor.c128) =
    (checkPairSq ("logmFrechet", a, e); F.logmFrechet2DC128 (a, e))

  fun logmFrechetReal (a : Tensor.f64, e : Tensor.f64) =
    logmFrechet (Tensor.cast TensorDtype.c128 a, Tensor.cast TensorDtype.c128 e)

  fun sqrtmFrechet (a : Tensor.c128, e : Tensor.c128) =
    (checkPairSq ("sqrtmFrechet", a, e); F.sqrtmFrechet2DC128 (a, e))

  fun sqrtmFrechetReal (a : Tensor.f64, e : Tensor.f64) =
    sqrtmFrechet (Tensor.cast TensorDtype.c128 a, Tensor.cast TensorDtype.c128 e)

  fun expmCond (a : Tensor.f64) : real =
    let
      val () = C.checkFinite ("expmCond", a)
      val () = case I.shape a of [r, c] => if r = c then () else TensorError.fail (TensorError.ShapeMismatch, "expmCond: matrix must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "expmCond: expected 2-D matrix")
    in F.expmCond2DF64 a end

  fun logmCond (a : Tensor.c128) : real =
    let
      val () = C.checkFinite ("logmCond", a)
      val () = case I.shape a of [r, c] => if r = c then () else TensorError.fail (TensorError.ShapeMismatch, "logmCond: matrix must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "logmCond: expected 2-D matrix")
    in F.logmCond2DC128 a end

  fun sqrtmCond (a : Tensor.c128) : real =
    let
      val () = C.checkFinite ("sqrtmCond", a)
      val () = case I.shape a of [r, c] => if r = c then () else TensorError.fail (TensorError.ShapeMismatch, "sqrtmCond: matrix must be square")
        | _ => TensorError.fail (TensorError.ShapeMismatch, "sqrtmCond: expected 2-D matrix")
    in F.sqrtmCond2DC128 a end

  fun care {a, b, q, r, s} = F.care2DF64 (a, b, q, r, s)
  fun dare {a, b, q, r, s} = F.dare2DF64 (a, b, q, r, s)
end
