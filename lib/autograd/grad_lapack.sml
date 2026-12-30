(* Differentiable dense linear algebra primitives over `Lapack` with exact
   first- and higher-order reverse-mode adjoints and degeneracy broadening.

   Implements: GRAD_LAPACK *)
structure GradLapack :> GRAD_LAPACK =
struct
  structure A = Autograd

  fun checkLapackFloat (opName : string, x : 'a Tensor.t) : unit =
    case Tensor.dtypeId x of
      TensorDtype.F64 => ()
    | TensorDtype.F32 => ()
    | _ =>
        AutogradError.fail (AutogradError.UnsupportedDtype,
          opName ^ ": requires float64 or float32 tensor, got "
          ^ TensorDtype.name (Tensor.dtype x))

  fun checkSameDtype (opName : string, a : 'a Tensor.t, b : 'b Tensor.t) : unit =
    if Tensor.dtypeId a = Tensor.dtypeId b then ()
    else
      AutogradError.fail (AutogradError.DtypeMismatch,
        opName ^ ": dtype mismatch (" ^ TensorDtype.name (Tensor.dtype a)
        ^ " vs " ^ TensorDtype.name (Tensor.dtype b) ^ ")")

  fun checkMatrixRank (opName : string, x : 'a Tensor.t, minRank : int) : unit =
    let
      val rk = Tensor.rank x
    in
      if rk < minRank then
        AutogradError.fail (AutogradError.ShapeMismatch,
          opName ^ ": expected tensor of rank >= " ^ Int.toString minRank
          ^ ", got rank " ^ Int.toString rk)
      else ()
    end

  fun checkSquare (opName : string, x : 'a Tensor.t) : unit =
    let
      val shp = Tensor.shape x
      val rk = List.length shp
    in
      if rk < 2 then
        AutogradError.fail (AutogradError.ShapeMismatch,
          opName ^ ": expected matrix/batch of rank >= 2, got rank " ^ Int.toString rk)
      else
        let
          val m = List.nth (shp, rk - 2)
          val n = List.nth (shp, rk - 1)
        in
          if m <> n then
            AutogradError.fail (AutogradError.ShapeMismatch,
              opName ^ ": expected square matrix in last two dims, got "
              ^ Int.toString m ^ "x" ^ Int.toString n)
          else ()
        end
    end

  fun mapTensorError (opName : string, ex : exn) : 'a =
    case ex of
      TensorError.TensorError {code, message} =>
        let
          val ac =
            case code of
              TensorError.ShapeMismatch => AutogradError.ShapeMismatch
            | TensorError.BroadcastError => AutogradError.ShapeMismatch
            | TensorError.InvalidShape => AutogradError.ShapeMismatch
            | TensorError.DtypeMismatch => AutogradError.DtypeMismatch
            | TensorError.UnsupportedDtype => AutogradError.UnsupportedDtype
            | TensorError.NonFiniteInput => AutogradError.NonFiniteGradient
            | TensorError.ConvergenceFailure => AutogradError.DegenerateSpectrum
            | _ => AutogradError.InvalidArgument
        in
          AutogradError.fail (ac, opName ^ ": " ^ message)
        end
    | _ => raise ex

  fun wrapLapack (opName : string) (f : unit -> 'a) : 'a =
    f () handle ex as TensorError.TensorError _ => mapTensorError (opName, ex)

  fun scalarOf (dt : 'a TensorDtype.dtype, r : real) : 'a =
    Tensor.item (Tensor.cast dt (Tensor.scalar TensorDtype.f64 r))

  fun realScalarLike (like : 'a Tensor.t, r : real) : 'a Tensor.t =
    Tensor.scalar (Tensor.dtype like) (scalarOf (Tensor.dtype like, r))

  fun unbroadcastTensor (g : 'a Tensor.t, targetShape : int list) : 'a Tensor.t =
    let
      val gShape = Tensor.shape g
    in
      if gShape = targetShape then g
      else if null targetShape then Tensor.sum {axes = NONE, keepdims = false} g
      else
        let
          val rg = List.length gShape
          val rt = List.length targetShape
          val lead = rg - rt
          val g1 =
            if lead = 0 then g
            else Tensor.sum {axes = SOME (List.tabulate (lead, fn i => i)), keepdims = false} g
          val g1Shape = Tensor.shape g1
          fun collect (_, [], [], acc) = List.rev acc
            | collect (i, dt :: dts, dg :: dgs, acc) =
                collect (i + 1, dts, dgs, if dt = 1 andalso dg <> 1 then i :: acc else acc)
            | collect _ = []
          val unitAxes = collect (0, targetShape, g1Shape, [])
          val g2 =
            if null unitAxes then g1
            else Tensor.sum {axes = SOME unitAxes, keepdims = true} g1
        in
          if Tensor.shape g2 = targetShape then g2
          else Tensor.reshape (g2, targetShape)
        end
    end

  fun unbroadcastVar (g : 'a A.var, targetShape : int list) : 'a A.var =
    let
      val gShape = A.shape g
    in
      if gShape = targetShape then g
      else if null targetShape then A.sum {axes = NONE, keepdims = false} g
      else
        let
          val rg = List.length gShape
          val rt = List.length targetShape
          val lead = rg - rt
          val g1 =
            if lead = 0 then g
            else A.sum {axes = SOME (List.tabulate (lead, fn i => i)), keepdims = false} g
          val g1Shape = A.shape g1
          fun collect (_, [], [], acc) = List.rev acc
            | collect (i, dt :: dts, dg :: dgs, acc) =
                collect (i + 1, dts, dgs, if dt = 1 andalso dg <> 1 then i :: acc else acc)
            | collect _ = []
          val unitAxes = collect (0, targetShape, g1Shape, [])
          val g2 =
            if null unitAxes then g1
            else A.sum {axes = SOME unitAxes, keepdims = true} g1
        in
          if A.shape g2 = targetShape then g2
          else A.reshape (g2, targetShape)
        end
    end

  fun isVecRhs (sa : int list, sb : int list) : bool =
    let
      val ra = List.length sa
      val rb = List.length sb
      val n = if ra >= 2 then List.nth (sa, ra - 1) else 0
    in
      if ra < 2 orelse rb < 1 then false
      else if rb = 1 then true
      else if rb = ra - 1 andalso List.nth (sb, rb - 1) = n
              andalso (rb < 2 orelse List.nth (sb, rb - 2) <> n) then true
      else false
    end

  fun validateBroadening (opName : string, broadening : real option) : real option =
    case broadening of
      NONE => NONE
    | SOME eps =>
        if eps < 0.0 orelse not (Real.isFinite eps) then
          AutogradError.fail (AutogradError.InvalidArgument,
            opName ^ ": broadening must be non-negative and finite")
        else if Real.== (eps, 0.0) then NONE
        else SOME eps

  fun safeRecipFactorTensor (diff : 'a Tensor.t, broadening : real option) : 'a Tensor.t =
    let
      val dt = Tensor.dtype diff
      val diff64 = Tensor.cast TensorDtype.f64 diff
      val v = Tensor.toRealVector diff64
      val n = RealVector.length v
      val res =
        case broadening of
          SOME eps =>
            let val eps2 = eps * eps
            in
              RealVector.tabulate (n, fn i =>
                let val d = RealVector.sub (v, i)
                in d / (d * d + eps2) end)
            end
        | NONE =>
            RealVector.tabulate (n, fn i =>
              let val d = RealVector.sub (v, i)
              in
                if Real.== (d, 0.0) then 0.0
                else if Real.abs d < 1.0e~12 then d / (d * d + 1.0e~24)
                else 1.0 / d
              end)
    in
      Tensor.cast dt (Tensor.fromRealVector (Tensor.shape diff, res))
    end

  fun safeRecipFactorVar (diff : 'a A.var, broadening : real option) : 'a A.var =
    let
      val pDiff = A.primal diff
    in
      case broadening of
        SOME eps =>
          let val eps2 = A.const (realScalarLike (pDiff, eps * eps))
          in A.divOp (diff, A.add (A.mul (diff, diff), eps2)) end
      | NONE =>
          let
            val thresh = realScalarLike (pDiff, 1.0e~12)
            val eps24 = A.const (realScalarLike (pDiff, 1.0e~24))
            val ones = A.const (Tensor.onesLike pDiff)
            val smallMask = Tensor.lt (Tensor.abs pDiff, thresh)
            val safeDiff = A.whereOp (smallMask, ones, diff)
            val regBranch = A.divOp (ones, safeDiff)
            val smallBranch = A.divOp (diff, A.add (A.mul (diff, diff), eps24))
          in
            A.whereOp (smallMask, smallBranch, regBranch)
          end
    end

  fun tensorAllFinite (t : 'a Tensor.t) : bool =
    let
      val v = Tensor.toRealVector (Tensor.cast TensorDtype.f64 t)
      val n = RealVector.length v
      fun loop i =
        if i >= n then true
        else if Real.isFinite (RealVector.sub (v, i)) then loop (i + 1)
        else false
    in
      loop 0
    end

  fun offDiagMask (dt : 'a TensorDtype.dtype, n : int) : 'a Tensor.t =
    Tensor.sub (Tensor.ones dt [n, n], Tensor.identity dt n)

  fun diagFromVecTensor (v : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype v
      val rk = Tensor.rank v
      val n = Tensor.dim (v, rk - 1)
      val eyeN = Tensor.identity dt n
    in
      Tensor.mul (Tensor.unsqueeze (v, rk), eyeN)
    end

  fun diagFromVecVar (v : 'a A.var) : 'a A.var =
    let
      val dt = A.dtype v
      val rk = A.rank v
      val n = List.nth (A.shape v, rk - 1)
      val eyeN = A.const (Tensor.identity dt n)
    in
      A.mul (A.unsqueeze (v, rk), eyeN)
    end

  (* ---- solve ---- *)

  fun solve (a : 'a A.var, b : 'a A.var) : 'a A.var =
    let
      val pa = A.primal a
      val pb = A.primal b
      val () = checkLapackFloat ("solve", pa)
      val () = checkSameDtype ("solve", pa, pb)
      val () = checkSquare ("solve", pa)
      val () = checkMatrixRank ("solve rhs", pb, 1)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
      val vecMode = isVecRhs (sa, sb)
    in
      A.customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          let
            val x = wrapLapack "solve" (fn () => Lapack.solve (xa, xb))
          in
            (x,
             fn gX =>
               if Tensor.size gX = 0 then [Tensor.zerosLike xa, Tensor.zerosLike xb]
               else
                 let
                   val x2 = if vecMode then Tensor.unsqueeze (x, Tensor.rank x) else x
                   val gx2 = if vecMode then Tensor.unsqueeze (gX, Tensor.rank gX) else gX
                   val gb2 = wrapLapack "solve.bwd" (fn () => Lapack.solve (Tensor.transpose2d xa, gx2))
                   val gaRaw = Tensor.neg (Blas.matmul (gb2, Tensor.transpose2d x2))
                   val gbRaw = if vecMode then Tensor.squeeze (gb2, SOME [Tensor.rank gb2 - 1]) else gb2
                 in
                   [unbroadcastTensor (gaRaw, sa), unbroadcastTensor (gbRaw, sb)]
                 end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "solve: internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let
            val vx = solve (va, vb)
          in
            (vx,
             fn gX =>
               if A.size gX = 0 then [A.const (Tensor.zerosLike (A.primal va)), A.const (Tensor.zerosLike (A.primal vb))]
               else
                 let
                   val x2 = if vecMode then A.unsqueeze (vx, A.rank vx) else vx
                   val gx2 = if vecMode then A.unsqueeze (gX, A.rank gX) else gX
                   val gb2 = solve (A.transpose2d va, gx2)
                   val gaRaw = A.neg (A.matmul (gb2, A.transpose2d x2))
                   val gbRaw = if vecMode then A.squeeze (gb2, SOME [A.rank gb2 - 1]) else gb2
                 in
                   [unbroadcastVar (gaRaw, sa), unbroadcastVar (gbRaw, sb)]
                 end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "solve: internal arity"))
      } [a, b]
    end

  (* ---- inv ---- *)

  fun inv (a : 'a A.var) : 'a A.var =
    let
      val pa = A.primal a
      val () = checkLapackFloat ("inv", pa)
      val () = checkSquare ("inv", pa)
    in
      A.customVjpHigherOrder {
        forward = (fn [xa] =>
          let val y = wrapLapack "inv" (fn () => Lapack.inv xa)
          in
            (y,
             fn gY =>
               if Tensor.size gY = 0 then [Tensor.zerosLike xa]
               else
                 let val yt = Tensor.transpose2d y
                 in [Tensor.neg (Blas.matmul (yt, Blas.matmul (gY, yt)))] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "inv: internal arity")),
        forwardVar = SOME (fn [va] =>
          let val vy = inv va
          in
            (vy,
             fn gY =>
               if A.size gY = 0 then [A.const (Tensor.zerosLike (A.primal va))]
               else
                 let val yt = A.transpose2d vy
                 in [A.neg (A.matmul (yt, A.matmul (gY, yt)))] end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "inv: internal arity"))
      } [a]
    end

  (* ---- slogdet & det ---- *)

  fun slogdet (a : 'a A.var) : {sign : 'a Tensor.t, logabsdet : 'a A.var} =
    let
      val pa = A.primal a
      val () = checkLapackFloat ("slogdet", pa)
      val () = checkSquare ("slogdet", pa)
      val dt = Tensor.dtype pa
      val {sign = sgn, logabsdet = l64} = wrapLapack "slogdet" (fn () => Lapack.slogdet pa)
      val l0 = Tensor.cast dt l64
      val ladVar =
        A.customVjpHigherOrder {
          forward = (fn [xa] =>
            (l0,
             fn gL =>
               if Tensor.size xa = 0 orelse Tensor.size gL = 0 then [Tensor.zerosLike xa]
               else
                 let
                   val invAT = Tensor.transpose2d (wrapLapack "slogdet.bwd" (fn () => Lapack.inv xa))
                   val rk = Tensor.rank gL
                   val gL2 = Tensor.unsqueeze (Tensor.unsqueeze (gL, rk), rk + 1)
                 in
                   [Tensor.mul (gL2, invAT)]
                 end)
            | _ => AutogradError.fail (AutogradError.InvalidArgument, "slogdet: internal arity")),
          forwardVar = SOME (fn [va] =>
            let
              val {logabsdet = vLad, ...} = slogdet va
            in
              (vLad,
               fn gL =>
                 if A.size va = 0 orelse A.size gL = 0 then [A.const (Tensor.zerosLike (A.primal va))]
                 else
                   let
                     val invAT = A.transpose2d (inv va)
                     val rk = A.rank gL
                     val gL2 = A.unsqueeze (A.unsqueeze (gL, rk), rk + 1)
                   in
                     [A.mul (gL2, invAT)]
                   end)
            end
            | _ => AutogradError.fail (AutogradError.InvalidArgument, "slogdet: internal arity"))
        } [a]
    in
      {sign = sgn, logabsdet = ladVar}
    end

  fun detSingularAdj2D (aSlice : 'a Tensor.t) : 'a Tensor.t =
    let
      val dt = Tensor.dtype aSlice
      val n = Tensor.dim (aSlice, 0)
      val {u, s = s64, vh} = Lapack.svd {mode = Lapack.SvdFull, algo = Lapack.SvdBidiagQr} aSlice
      val sgnU = Tensor.item (Tensor.cast TensorDtype.f64 (#sign (Lapack.slogdet u)))
      val sgnV = Tensor.item (Tensor.cast TensorDtype.f64 (#sign (Lapack.slogdet vh)))
      val sVec = Tensor.toRealVector s64
      val signUV = sgnU * sgnV
      val cofs = RealVector.tabulate (n, fn i =>
        let
          fun prod (j, acc) =
            if j >= n then acc
            else if j = i then prod (j + 1, acc)
            else prod (j + 1, acc * RealVector.sub (sVec, j))
        in
          signUV * prod (0, 1.0)
        end)
      val diagT = Tensor.cast dt (diagFromVecTensor (Tensor.fromRealVector ([n], cofs)))
    in
      Blas.matmul (u, Blas.matmul (diagT, vh))
    end

  fun det (a : 'a A.var) : 'a A.var =
    let
      val pa = A.primal a
      val () = checkLapackFloat ("det", pa)
      val () = checkSquare ("det", pa)
    in
      A.customVjpHigherOrder {
        forward = (fn [xa] =>
          let
            val () = checkSquare ("det", xa)
            val dt = Tensor.dtype xa
            val shp = Tensor.shape xa
            val rk = List.length shp
            val n = List.nth (shp, rk - 1)
            val bShp = List.take (shp, rk - 2)
            val bCount = List.foldl op * 1 bShp
            val d = wrapLapack "det" (fn () => Lapack.det xa)
          in
            (d,
             fn gD =>
               if bCount = 0 then [Tensor.zerosLike xa]
               else if n = 0 then [Tensor.zerosLike xa]
               else
                 let
                   val x3 = Tensor.reshape (xa, [bCount, n, n])
                   val d1 = Tensor.reshape (d, [bCount])
                   val g1 = Tensor.reshape (gD, [bCount])
                   fun oneBatch idx =
                     let
                       val aSl = Tensor.slice (x3, [Tensor.Idx idx])
                       val dSl = Tensor.slice (d1, [Tensor.Idx idx])
                       val gSl = Tensor.slice (g1, [Tensor.Idx idx])
                       val dVal = Tensor.item (Tensor.cast TensorDtype.f64 dSl)
                       val gFin = Real.isFinite (Tensor.item (Tensor.cast TensorDtype.f64 gSl))
                       val adjT =
                         if Real.abs dVal > 0.0 then
                           (let
                              val invAT = Tensor.transpose2d (Lapack.inv aSl)
                              val cand = Tensor.mul (Tensor.mul (gSl, dSl), invAT)
                            in
                              if gFin andalso not (tensorAllFinite cand) then
                                Tensor.mul (gSl, detSingularAdj2D aSl)
                              else cand
                            end
                            handle TensorError.TensorError _ =>
                              Tensor.mul (gSl, detSingularAdj2D aSl))
                         else
                           Tensor.mul (gSl, detSingularAdj2D aSl)
                     in
                       adjT
                     end
                   val res3 = Tensor.stack {axis = 0} (List.tabulate (bCount, oneBatch))
                   val _ = dt
                 in
                   [Tensor.reshape (res3, shp)]
                 end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "det: internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val vd = det va
          in
            (vd,
             fn gD =>
               if A.size va = 0 orelse A.size gD = 0 then [A.const (Tensor.zerosLike (A.primal va))]
               else
                 let
                   val invAT = A.transpose2d (inv va)
                   val rk = A.rank gD
                   val scale = A.unsqueeze (A.unsqueeze (A.mul (gD, vd), rk), rk + 1)
                 in
                   [A.mul (scale, invAT)]
                 end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "det: internal arity"))
      } [a]
    end

  (* ---- cholesky ---- *)

  fun cholesky {uplo : Lapack.uplo} (a : 'a A.var) : 'a A.var =
    let
      val pa = A.primal a
      val () = checkLapackFloat ("cholesky", pa)
      val () = checkSquare ("cholesky", pa)
      val isUpper = case uplo of Lapack.Upper => true | Lapack.Lower => false
    in
      A.customVjpHigherOrder {
        forward = (fn [xa] =>
          let
            val half = realScalarLike (xa, 0.5)
            val xaSym = Tensor.mul (half, Tensor.add (xa, Tensor.transpose2d xa))
            val fac = wrapLapack "cholesky" (fn () => Lapack.cholesky {uplo = uplo} xaSym)
          in
            (fac,
             fn gFac =>
               if Tensor.size gFac = 0 then [Tensor.zerosLike xa]
               else
                 let
                   val (lT, gLTril, triTrans) =
                     if isUpper then
                       (fac, Tensor.transpose2d (Tensor.triu (gFac, 0)), Blas.NoTrans)
                     else
                       (Tensor.transpose2d fac, Tensor.tril (gFac, 0), Blas.Trans)
                   val m = Blas.matmul (lT, gLTril)
                   val phi = Tensor.mul (half, Tensor.add (Tensor.tril (m, 0), Tensor.tril (m, ~1)))
                   val y = wrapLapack "cholesky.bwd1" (fn () =>
                     Lapack.solveTriangular {uplo = uplo, trans = triTrans, unitDiag = false} (fac, phi))
                   val sT = wrapLapack "cholesky.bwd2" (fn () =>
                     Lapack.solveTriangular {uplo = uplo, trans = triTrans, unitDiag = false}
                       (fac, Tensor.transpose2d y))
                 in
                   [Tensor.mul (half, Tensor.add (sT, Tensor.transpose2d sT))]
                 end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "cholesky: internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val vFac = cholesky {uplo = uplo} va
            val half = A.const (realScalarLike (A.primal va, 0.5))
          in
            (vFac,
             fn gFac =>
               if A.size gFac = 0 then [A.const (Tensor.zerosLike (A.primal va))]
               else
                 let
                   val (lT, gLTril, triTrans) =
                     if isUpper then
                       (vFac, A.transpose2d (A.triu (gFac, 0)), Blas.NoTrans)
                     else
                       (A.transpose2d vFac, A.tril (gFac, 0), Blas.Trans)
                   val m = A.matmul (lT, gLTril)
                   val phi = A.mul (half, A.add (A.tril (m, 0), A.tril (m, ~1)))
                   val y = solveTriangular {uplo = uplo, trans = triTrans, unitDiag = false} (vFac, phi)
                   val sT = solveTriangular {uplo = uplo, trans = triTrans, unitDiag = false} (vFac, A.transpose2d y)
                 in
                   [A.mul (half, A.add (sT, A.transpose2d sT))]
                 end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "cholesky: internal arity"))
      } [a]
    end

  (* ---- solveTriangular ---- *)

  and solveTriangular {uplo : Lapack.uplo, trans : Blas.trans, unitDiag : bool}
                      (a : 'a A.var, b : 'a A.var) : 'a A.var =
    let
      val pa = A.primal a
      val pb = A.primal b
      val () = checkLapackFloat ("solveTriangular", pa)
      val () = checkSameDtype ("solveTriangular", pa, pb)
      val () = checkSquare ("solveTriangular", pa)
      val () = checkMatrixRank ("solveTriangular rhs", pb, 1)
      val sa = Tensor.shape pa
      val sb = Tensor.shape pb
      val vecMode = isVecRhs (sa, sb)
      val isUpper = case uplo of Lapack.Upper => true | Lapack.Lower => false
      val isTrans = case trans of Blas.NoTrans => false | Blas.Trans => true | Blas.ConjTrans => true
      val oppTr = if isTrans then Blas.NoTrans else Blas.Trans
      val triDiagOff = if unitDiag then (if isUpper then 1 else ~1) else 0
    in
      A.customVjpHigherOrder {
        forward = (fn [xa, xb] =>
          let
            val x = wrapLapack "solveTriangular" (fn () =>
              Lapack.solveTriangular {uplo = uplo, trans = trans, unitDiag = unitDiag} (xa, xb))
          in
            (x,
             fn gX =>
               if Tensor.size gX = 0 then [Tensor.zerosLike xa, Tensor.zerosLike xb]
               else
                 let
                   val x2 = if vecMode then Tensor.unsqueeze (x, Tensor.rank x) else x
                   val gx2 = if vecMode then Tensor.unsqueeze (gX, Tensor.rank gX) else gX
                   val gb2 = wrapLapack "solveTriangular.bwd" (fn () =>
                     Lapack.solveTriangular {uplo = uplo, trans = oppTr, unitDiag = unitDiag} (xa, gx2))
                   val gaUnmasked =
                     Tensor.neg (if isTrans then Blas.matmul (x2, Tensor.transpose2d gb2)
                                 else Blas.matmul (gb2, Tensor.transpose2d x2))
                   val gaTri =
                     if isUpper then Tensor.triu (gaUnmasked, triDiagOff)
                     else Tensor.tril (gaUnmasked, triDiagOff)
                   val gbRaw = if vecMode then Tensor.squeeze (gb2, SOME [Tensor.rank gb2 - 1]) else gb2
                 in
                   [unbroadcastTensor (gaTri, sa), unbroadcastTensor (gbRaw, sb)]
                 end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "solveTriangular: internal arity")),
        forwardVar = SOME (fn [va, vb] =>
          let
            val vx = solveTriangular {uplo = uplo, trans = trans, unitDiag = unitDiag} (va, vb)
          in
            (vx,
             fn gX =>
               if A.size gX = 0 then
                 [A.const (Tensor.zerosLike (A.primal va)), A.const (Tensor.zerosLike (A.primal vb))]
               else
                 let
                   val x2 = if vecMode then A.unsqueeze (vx, A.rank vx) else vx
                   val gx2 = if vecMode then A.unsqueeze (gX, A.rank gX) else gX
                   val gb2 = solveTriangular {uplo = uplo, trans = oppTr, unitDiag = unitDiag} (va, gx2)
                   val gaUnmasked =
                     A.neg (if isTrans then A.matmul (x2, A.transpose2d gb2)
                            else A.matmul (gb2, A.transpose2d x2))
                   val gaTri =
                     if isUpper then A.triu (gaUnmasked, triDiagOff)
                     else A.tril (gaUnmasked, triDiagOff)
                   val gbRaw = if vecMode then A.squeeze (gb2, SOME [A.rank gb2 - 1]) else gb2
                 in
                   [unbroadcastVar (gaTri, sa), unbroadcastVar (gbRaw, sb)]
                 end)
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "solveTriangular: internal arity"))
      } [a, b]
    end

  (* ---- eigh ---- *)

  fun eigh {broadening : real option} (a : 'a A.var) : 'a A.var * 'a A.var =
    let
      val pa = A.primal a
      val () = checkLapackFloat ("eigh", pa)
      val () = checkSquare ("eigh", pa)
      val effBroad = validateBroadening ("eigh", broadening)
      val dt = Tensor.dtype pa
      fun buildF (w : 'a Tensor.t) : 'a Tensor.t =
        let
          val rk = Tensor.rank w
          val n = Tensor.dim (w, rk - 1)
          val diff = Tensor.sub (Tensor.unsqueeze (w, rk - 1), Tensor.unsqueeze (w, rk))
          val offMask = offDiagMask (dt, n)
        in
          Tensor.mul (offMask, safeRecipFactorTensor (diff, effBroad))
        end
      fun buildFVar (w : 'a A.var) : 'a A.var =
        let
          val rk = A.rank w
          val n = List.nth (A.shape w, rk - 1)
          val diff = A.sub (A.unsqueeze (w, rk - 1), A.unsqueeze (w, rk))
          val offMask = A.const (offDiagMask (dt, n))
        in
          A.mul (offMask, safeRecipFactorVar (diff, effBroad))
        end
    in
      case A.customVjpMultiHigherOrder {
        forward = (fn [xa] =>
          let
            val half = realScalarLike (xa, 0.5)
            val xaSym = Tensor.mul (half, Tensor.add (xa, Tensor.transpose2d xa))
            val {values = w64, vectors = q} = wrapLapack "eigh" (fn () =>
              Lapack.eigh {uplo = Lapack.Lower} xaSym)
            val w = Tensor.cast dt w64
          in
            ([w, q],
             fn [gW, gQ] =>
               if Tensor.size xa = 0 then [Tensor.zerosLike xa]
               else
                 let
                   val diagGW = diagFromVecTensor gW
                   val fMat = buildF w
                   val qtGQ = Blas.matmul (Tensor.transpose2d q, gQ)
                   val m = Tensor.mul (fMat, qtGQ)
                   val symM = Tensor.mul (half, Tensor.add (m, Tensor.transpose2d m))
                   val core = Tensor.add (diagGW, symM)
                 in
                   [Blas.matmul (q, Blas.matmul (core, Tensor.transpose2d q))]
                 end
             | _ => AutogradError.fail (AutogradError.InvalidArgument, "eigh: internal arity"))
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "eigh: internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val (vw, vq) = eigh {broadening = effBroad} va
            val half = A.const (realScalarLike (A.primal va, 0.5))
          in
            ([vw, vq],
             fn [gW, gQ] =>
               if A.size va = 0 then [A.const (Tensor.zerosLike (A.primal va))]
               else
                 let
                   val diagGW = diagFromVecVar gW
                   val fMat = buildFVar vw
                   val qtGQ = A.matmul (A.transpose2d vq, gQ)
                   val m = A.mul (fMat, qtGQ)
                   val symM = A.mul (half, A.add (m, A.transpose2d m))
                   val core = A.add (diagGW, symM)
                 in
                   [A.matmul (vq, A.matmul (core, A.transpose2d vq))]
                 end
             | _ => AutogradError.fail (AutogradError.InvalidArgument, "eigh: internal arity"))
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "eigh: internal arity"))
      } [a] of
        [w, q] => (w, q)
      | _ => AutogradError.fail (AutogradError.InvalidArgument, "eigh: internal output count")
    end

  (* ---- svd ---- *)

  fun svd {mode : Lapack.svd_mode, broadening : real option} (a : 'a A.var)
    : 'a A.var * 'a A.var * 'a A.var =
    let
      val pa = A.primal a
      val () = checkLapackFloat ("svd", pa)
      val () = checkMatrixRank ("svd", pa, 2)
      val effBroad = validateBroadening ("svd", broadening)
      val dt = Tensor.dtype pa
      val fullMatrices = case mode of Lapack.SvdFull => true | Lapack.SvdReduced => false
      fun safeSInvTensor (s : 'a Tensor.t) : 'a Tensor.t =
        let
          val s64 = Tensor.cast TensorDtype.f64 s
          val v = Tensor.toRealVector s64
          val n = RealVector.length v
          val res =
            case effBroad of
              SOME eps =>
                let val eps2 = eps * eps
                in RealVector.tabulate (n, fn i => let val x = RealVector.sub (v, i) in x / (x * x + eps2) end) end
            | NONE =>
                RealVector.tabulate (n, fn i =>
                  let val x = RealVector.sub (v, i)
                  in if Real.abs x <= 1.0e~15 then 0.0 else 1.0 / x end)
        in
          Tensor.cast dt (Tensor.fromRealVector (Tensor.shape s, res))
        end
      fun safeSInvVar (s : 'a A.var) : 'a A.var =
        let
          val ps = A.primal s
        in
          case effBroad of
            SOME eps =>
              let val eps2 = A.const (realScalarLike (ps, eps * eps))
              in A.divOp (s, A.add (A.mul (s, s), eps2)) end
          | NONE =>
              let
                val thresh = realScalarLike (ps, 1.0e~15)
                val zeros = A.const (Tensor.zerosLike ps)
                val ones = A.const (Tensor.onesLike ps)
                val smallMask = Tensor.le (Tensor.abs ps, thresh)
                val safeS = A.whereOp (smallMask, ones, s)
              in
                A.whereOp (smallMask, zeros, A.divOp (ones, safeS))
              end
        end
      fun buildFSvd (s : 'a Tensor.t) : 'a Tensor.t =
        let
          val rk = Tensor.rank s
          val k = Tensor.dim (s, rk - 1)
          val s2 = Tensor.mul (s, s)
          val diff = Tensor.sub (Tensor.unsqueeze (s2, rk - 1), Tensor.unsqueeze (s2, rk))
          val offMask = offDiagMask (dt, k)
        in
          Tensor.mul (offMask, safeRecipFactorTensor (diff, effBroad))
        end
      fun buildFSvdVar (s : 'a A.var) : 'a A.var =
        let
          val rk = A.rank s
          val k = List.nth (A.shape s, rk - 1)
          val s2 = A.mul (s, s)
          val diff = A.sub (A.unsqueeze (s2, rk - 1), A.unsqueeze (s2, rk))
          val offMask = A.const (offDiagMask (dt, k))
        in
          A.mul (offMask, safeRecipFactorVar (diff, effBroad))
        end
    in
      case A.customVjpMultiHigherOrder {
        forward = (fn [xa] =>
          let
            val () = checkMatrixRank ("svd", xa, 2)
            val shp = Tensor.shape xa
            val rk = List.length shp
            val m = List.nth (shp, rk - 2)
            val n = List.nth (shp, rk - 1)
            val k = Int.min (m, n)
            val {u, s = s64, vh} = wrapLapack "svd" (fn () =>
              Lapack.svd {mode = mode, algo = Lapack.SvdBidiagQr} xa)
            val s = Tensor.cast dt s64
          in
            ([u, s, vh],
             fn [gU, gS, gVh] =>
               if Tensor.size xa = 0 orelse k = 0 then [Tensor.zerosLike xa]
               else
                 let
                   val kRange = Tensor.Range {start = SOME 0, stop = SOME k, step = NONE}
                   val uk = if fullMatrices andalso m > k then Tensor.slice (u, [Tensor.Ellipsis, Tensor.All, kRange]) else u
                   val gUk = if fullMatrices andalso m > k then Tensor.slice (gU, [Tensor.Ellipsis, Tensor.All, kRange]) else gU
                   val vhk = if fullMatrices andalso n > k then Tensor.slice (vh, [Tensor.Ellipsis, kRange, Tensor.All]) else vh
                   val gVhk = if fullMatrices andalso n > k then Tensor.slice (gVh, [Tensor.Ellipsis, kRange, Tensor.All]) else gVh
                   val vk = Tensor.transpose2d vhk
                   val gVk = Tensor.transpose2d gVhk
                   val ukT = Tensor.transpose2d uk
                   val vkT = vhk
                   val uTGu = Blas.matmul (ukT, gUk)
                   val vTGv = Blas.matmul (vkT, gVk)
                   val fMat = buildFSvd s
                   val jU = Tensor.mul (fMat, Tensor.sub (uTGu, Tensor.transpose2d uTGu))
                   val jV = Tensor.mul (fMat, Tensor.sub (vTGv, Tensor.transpose2d vTGv))
                   val diagGS = diagFromVecTensor gS
                   val sigmaDiag = diagFromVecTensor s
                   val coreMid = Tensor.add (diagGS,
                     Tensor.add (Blas.matmul (jU, sigmaDiag), Blas.matmul (sigmaDiag, jV)))
                   val gACore = Blas.matmul (uk, Blas.matmul (coreMid, vhk))
                   val sInvDiag = diagFromVecTensor (safeSInvTensor s)
                   val gA1 =
                     if m > k then
                       let
                         val uPerp = Tensor.sub (gUk, Blas.matmul (uk, uTGu))
                         val uPerpAdj =
                           if fullMatrices then
                             let
                               val pRange = Tensor.Range {start = SOME k, stop = SOME m, step = NONE}
                               val up = Tensor.slice (u, [Tensor.Ellipsis, Tensor.All, pRange])
                               val gUp = Tensor.slice (gU, [Tensor.Ellipsis, Tensor.All, pRange])
                             in
                               Tensor.sub (uPerp, Blas.matmul (up, Blas.matmul (Tensor.transpose2d gUp, uk)))
                             end
                           else uPerp
                         val termU = Blas.matmul (uPerpAdj, Blas.matmul (sInvDiag, vhk))
                       in Tensor.add (gACore, termU) end
                     else gACore
                   val gA2 =
                     if n > k then
                       let
                         val vPerpT = Tensor.sub (gVhk, Blas.matmul (Blas.matmul (gVhk, vk), vhk))
                         val vPerpTAdj =
                           if fullMatrices then
                             let
                               val pRange = Tensor.Range {start = SOME k, stop = SOME n, step = NONE}
                               val vhp = Tensor.slice (vh, [Tensor.Ellipsis, pRange, Tensor.All])
                               val gVhp = Tensor.slice (gVh, [Tensor.Ellipsis, pRange, Tensor.All])
                             in
                               Tensor.sub (vPerpT, Blas.matmul (Blas.matmul (vhk, Tensor.transpose2d gVhp), vhp))
                             end
                           else vPerpT
                         val termV = Blas.matmul (uk, Blas.matmul (sInvDiag, vPerpTAdj))
                       in Tensor.add (gA1, termV) end
                     else gA1
                 in
                   [gA2]
                 end
             | _ => AutogradError.fail (AutogradError.InvalidArgument, "svd: internal arity"))
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "svd: internal arity")),
        forwardVar = SOME (fn [va] =>
          let
            val () = checkMatrixRank ("svd", A.primal va, 2)
            val shp = A.shape va
            val rk = List.length shp
            val m = List.nth (shp, rk - 2)
            val n = List.nth (shp, rk - 1)
            val k = Int.min (m, n)
            val (vu, vs, vvh) = svd {mode = mode, broadening = effBroad} va
          in
            ([vu, vs, vvh],
             fn [gU, gS, gVh] =>
               if A.size va = 0 orelse k = 0 then [A.const (Tensor.zerosLike (A.primal va))]
               else
                 let
                   val kRange = Tensor.Range {start = SOME 0, stop = SOME k, step = NONE}
                   val uk = if fullMatrices andalso m > k then A.slice (vu, [Tensor.Ellipsis, Tensor.All, kRange]) else vu
                   val gUk = if fullMatrices andalso m > k then A.slice (gU, [Tensor.Ellipsis, Tensor.All, kRange]) else gU
                   val vhk = if fullMatrices andalso n > k then A.slice (vvh, [Tensor.Ellipsis, kRange, Tensor.All]) else vvh
                   val gVhk = if fullMatrices andalso n > k then A.slice (gVh, [Tensor.Ellipsis, kRange, Tensor.All]) else gVh
                   val vk = A.transpose2d vhk
                   val gVk = A.transpose2d gVhk
                   val ukT = A.transpose2d uk
                   val uTGu = A.matmul (ukT, gUk)
                   val vTGv = A.matmul (vhk, gVk)
                   val fMat = buildFSvdVar vs
                   val jU = A.mul (fMat, A.sub (uTGu, A.transpose2d uTGu))
                   val jV = A.mul (fMat, A.sub (vTGv, A.transpose2d vTGv))
                   val diagGS = diagFromVecVar gS
                   val sigmaDiag = diagFromVecVar vs
                   val coreMid = A.add (diagGS,
                     A.add (A.matmul (jU, sigmaDiag), A.matmul (sigmaDiag, jV)))
                   val gACore = A.matmul (uk, A.matmul (coreMid, vhk))
                   val sInvDiag = diagFromVecVar (safeSInvVar vs)
                   val gA1 =
                     if m > k then
                       let
                         val uPerp = A.sub (gUk, A.matmul (uk, uTGu))
                         val uPerpAdj =
                           if fullMatrices then
                             let
                               val pRange = Tensor.Range {start = SOME k, stop = SOME m, step = NONE}
                               val up = A.slice (vu, [Tensor.Ellipsis, Tensor.All, pRange])
                               val gUp = A.slice (gU, [Tensor.Ellipsis, Tensor.All, pRange])
                             in
                               A.sub (uPerp, A.matmul (up, A.matmul (A.transpose2d gUp, uk)))
                             end
                           else uPerp
                         val termU = A.matmul (uPerpAdj, A.matmul (sInvDiag, vhk))
                       in A.add (gACore, termU) end
                     else gACore
                   val gA2 =
                     if n > k then
                       let
                         val vPerpT = A.sub (gVhk, A.matmul (A.matmul (gVhk, vk), vhk))
                         val vPerpTAdj =
                           if fullMatrices then
                             let
                               val pRange = Tensor.Range {start = SOME k, stop = SOME n, step = NONE}
                               val vhp = A.slice (vvh, [Tensor.Ellipsis, pRange, Tensor.All])
                               val gVhp = A.slice (gVh, [Tensor.Ellipsis, pRange, Tensor.All])
                             in
                               A.sub (vPerpT, A.matmul (A.matmul (vhk, A.transpose2d gVhp), vhp))
                             end
                           else vPerpT
                         val termV = A.matmul (uk, A.matmul (sInvDiag, vPerpTAdj))
                       in A.add (gA1, termV) end
                     else gA1
                 in
                   [gA2]
                 end
             | _ => AutogradError.fail (AutogradError.InvalidArgument, "svd: internal arity"))
          end
          | _ => AutogradError.fail (AutogradError.InvalidArgument, "svd: internal arity"))
      } [a] of
        [u, s, vh] => (u, s, vh)
      | _ => AutogradError.fail (AutogradError.InvalidArgument, "svd: internal output count")
    end
end
