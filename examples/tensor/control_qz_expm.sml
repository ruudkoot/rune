(* Standalone Rune-only example: Continuous-time LTI state-space analysis
   using Lapack.expm (state transition matrix), Lapack.qzReal & Lapack.eigGen
   (generalized descriptor system poles), and Lapack.lyapunovContinuous
   (controllability Gramian). *)
structure ControlQzExpmExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("control_qz_expm failed: " ^ msg)

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) = loop (rest, SOME dir)
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then loop (rest, SOME (String.extract (arg, 6, NONE)))
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  fun runExample () : unit =
    let
      val _ = print "=== 1. State Transition Matrix via Lapack.expm ===\n"
      (* Stable damped oscillator + coupled integrator *)
      val a = Tensor.fromList TensorDtype.f64 ([3, 3], [
        ~0.5,  1.2,  0.0,
        ~1.2, ~0.5,  0.3,
         0.0,  0.0, ~1.5
      ])
      val dt = 0.25
      val aPos = Tensor.map TensorDtype.f64 (fn x => x * dt) a
      val aNeg = Tensor.map TensorDtype.f64 (fn x => ~x * dt) a
      val phi = Lapack.expm aPos
      val phiInv = Lapack.expm aNeg
      val prod = Blas.matmul (phi, phiInv)
      val errExpm = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false}
        (Tensor.sub (prod, Tensor.identity TensorDtype.f64 3)))
      val () = need (errExpm < 1e~12, "expm(dt*A) * expm(-dt*A) = I")

      val _ = print "=== 2. Generalized Descriptor Poles via Lapack.qzReal & Lapack.eigGen ===\n"
      val eMat = Tensor.fromList TensorDtype.f64 ([3, 3], [
        2.0, 0.5, 0.0,
        0.0, 1.5, 0.2,
        0.0, 0.0, 1.0
      ])
      val {aa, bb, q, z, ...} = Lapack.qzReal (a, eMat)
      val recA = Blas.matmul (Blas.matmul (q, aa), Tensor.transpose2d z)
      val recE = Blas.matmul (Blas.matmul (q, bb), Tensor.transpose2d z)
      val resA = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} (Tensor.sub (a, recA)))
      val resE = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} (Tensor.sub (eMat, recE)))
      val () = need (resA < 1e~11 andalso resE < 1e~11, "QZ reconstruction A = Q*AA*Z^T, E = Q*BB*Z^T")

      val {alpha, beta, rightVectors, ...} = Lapack.eigGen (a, eMat)
      val aC = Tensor.cast TensorDtype.c128 a
      val eC = Tensor.cast TensorDtype.c128 eMat
      val av = Blas.matmul (aC, rightVectors)
      val ev = Blas.matmul (eC, rightVectors)
      val rhsScale = Tensor.cast TensorDtype.c128 (Tensor.unsqueeze (beta, 0))
      val lhs = Tensor.mul (av, rhsScale)
      val rhs = Tensor.mul (ev, Tensor.unsqueeze (alpha, 0))
      val resEig = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} (Tensor.sub (lhs, rhs)))
      val () = need (resEig < 1e~11, "generalized eigenproblem beta * A * V = alpha * E * V")

      val _ = print "=== 3. Continuous-Time Controllability Gramian via Lapack.lyapunovContinuous ===\n"
      val bCol = Tensor.fromList TensorDtype.f64 ([3, 1], [0.0, 1.0, 1.0])
      val qObs = Tensor.neg (Blas.matmul (bCol, Tensor.transpose2d bCol))
      val pGram = Lapack.lyapunovContinuous (a, qObs)
      val lyapRes = Tensor.add (Blas.matmul (a, pGram), Tensor.add (Blas.matmul (pGram, Tensor.transpose2d a), Tensor.neg qObs))
      val errLyap = Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} lyapRes)
      val () = need (errLyap < 1e~11, "Lyapunov residual A*P + P*A^T + B*B^T = 0")
      val _ = Lapack.cholesky {uplo = Lapack.Lower} pGram
    in
      print "control_qz_expm OK!\n"
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: control_qz_expm [--out DIR] [-h|--help]\n"
    | Run _ => runExample ()
end
