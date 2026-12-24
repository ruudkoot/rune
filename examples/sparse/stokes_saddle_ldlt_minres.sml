(* Standalone Rune-only example: Indefinite Stokes saddle-point system
   [A B^T; B 0] solved via SparseLdlt (LdltIndefinite 2x2 Bunch-Kaufman
   with exact Sylvester inertia) and compared against preconditioned
   MINRES / GMRES + ILUTP. Supports --out DIR and -h/--help. *)
structure StokesSaddleLdltMinresExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("stokes_saddle_ldlt_minres failed: " ^ msg)

  fun fmtE (x : real) : string = Real.fmt (StringCvt.SCI (SOME 3)) x

  fun writeText (path : string, text : string) : unit =
    let
      val outs = TextIO.openOut path
      val () = (TextIO.output (outs, text); TextIO.closeOut outs)
               handle ex => (TextIO.closeOut outs; raise ex)
    in () end

  fun ensureDir (dir : string) : unit =
    let
      val exists = (OS.FileSys.isDir dir handle OS.SysErr _ => false)
    in
      if exists then ()
      else
        let
          val parent = OS.Path.dir dir
          val () =
            if String.size parent > 0 andalso parent <> dir andalso parent <> "." andalso parent <> "/" then
              ensureDir parent
            else ()
        in
          OS.FileSys.mkDir dir
        end
    end

  fun withTempDir (f : string -> 'a) : 'a =
    let
      val base = OS.FileSys.tmpName ()
      val () = (OS.FileSys.remove base handle OS.SysErr _ => ())
      val () = OS.FileSys.mkDir base
      fun cleanup () =
        (let
           val ds = OS.FileSys.openDir base
           fun lp () =
             case OS.FileSys.readDir ds of
               NONE => ()
             | SOME nm =>
                 (if nm <> "." andalso nm <> ".." then
                    (OS.FileSys.remove (OS.Path.concat (base, nm)) handle OS.SysErr _ => ())
                  else ();
                  lp ())
           val () = (lp () handle ex => (OS.FileSys.closeDir ds; raise ex))
           val () = OS.FileSys.closeDir ds
         in
           OS.FileSys.rmDir base
         end)
        handle OS.SysErr _ => ()
    in
      (let val r = f base val () = cleanup () in r end)
      handle ex => (cleanup (); raise ex)
    end

  datatype cli_mode = Help | Run of string option

  fun parseArgs (args : string list) : cli_mode =
    let
      fun loop ([], outOpt) = Run outOpt
        | loop ("-h" :: _, _) = Help
        | loop ("--help" :: _, _) = Help
        | loop ("--out" :: dir :: rest, _) =
            if String.size dir = 0 then raise Fail "empty --out directory"
            else loop (rest, SOME dir)
        | loop (["--out"], _) = raise Fail "missing directory after --out"
        | loop (arg :: rest, outOpt) =
            if String.isPrefix "--out=" arg then
              let val dir = String.extract (arg, 6, NONE)
              in
                if String.size dir = 0 then raise Fail "empty --out directory"
                else loop (rest, SOME dir)
              end
            else raise Fail ("unknown argument: " ^ arg)
    in
      loop (args, NONE)
    end

  (* Build discrete 2D Stokes saddle-point matrix K = [A, B^T; B, 0]:
     - A: nu x nu SPD velocity block (1D/2D tridiagonal Laplacian)
     - B: np x nu full-row-rank divergence constraint matrix
     Total size n = nu + np with zero pressure diagonal. *)
  fun buildStokesSystem (nu : int, np : int) : SparseMat.f64 * SparseMat.f64 * SparseMat.f64 =
    let
      val ab = SparseBuild.CooBuilder.create TensorDtype.f64 (nu, nu)
      fun lpA i =
        if i >= nu then ()
        else
          (SparseBuild.CooBuilder.push (ab, i, i, 4.0);
           if i + 1 < nu then
             (SparseBuild.CooBuilder.push (ab, i, i + 1, ~1.0);
              SparseBuild.CooBuilder.push (ab, i + 1, i, ~1.0))
           else ();
           if i + 6 < nu then
             (SparseBuild.CooBuilder.push (ab, i, i + 6, ~0.5);
              SparseBuild.CooBuilder.push (ab, i + 6, i, ~0.5))
           else ();
           lpA (i + 1))
      val () = lpA 0
      val aMat = SparseBuild.CooBuilder.toCsr SparseBuild.Sum ab

      val bb = SparseBuild.CooBuilder.create TensorDtype.f64 (np, nu)
      val stride = nu div np
      fun lpB p =
        if p >= np then ()
        else
          let
            val c0 = p * stride
            val c1 = Int.min (nu - 1, c0 + 1)
            val c2 = Int.min (nu - 1, c0 + 2)
          in
            SparseBuild.CooBuilder.push (bb, p, c0, 1.0);
            if c1 <> c0 then SparseBuild.CooBuilder.push (bb, p, c1, ~0.7) else ();
            if c2 <> c1 andalso p + 1 < np then
              SparseBuild.CooBuilder.push (bb, p, c2, 0.35)
            else ();
            lpB (p + 1)
          end
      val () = lpB 0
      val bMat = SparseBuild.CooBuilder.toCsr SparseBuild.Sum bb
      val btMat = SparseMat.toCsr (SparseMat.transpose bMat)
      val zMat = SparseMat.empty TensorDtype.f64 (np, np)
      val kMat = SparseMat.bmat [[SOME aMat, SOME btMat], [SOME bMat, SOME zMat]]
    in
      (kMat, aMat, bMat)
    end

  fun vecNorm2 (t : Tensor.f64) : real =
    Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} t)

  fun runInDir (dir : string) : unit =
    let
      val nu = 36
      val np = 12
      val n = nu + np
      val (kMat, aMat, _) = buildStokesSystem (nu, np)
      val () = need (SparseMat.isSymmetric {tol = 1.0e~14} kMat, "Stokes K is symmetric")

      val rhs = Tensor.tabulate TensorDtype.f64 ([n], fn (i :: _) =>
        if i < nu then Math.sin (Real.fromInt (i + 1) * 0.2)
        else 0.25 * Math.cos (Real.fromInt (i - nu + 1) * 0.4)
        | [] => 0.0)

      val _ = print "=== 1. SparseLdlt (LdltIndefinite 2x2 Bunch-Kaufman) & Sylvester Inertia ===\n"
      val dOpts = SparseLdlt.defaultOptions
      val ldltOpts : SparseLdlt.options = {
        mode = SparseLdlt.LdltIndefinite,
        ordering = SparseOrder.Amd,
        pivTol = #pivTol dOpts,
        refineSteps = 2,
        limits = SparseError.defaultLimits
      }
      val sym = SparseLdlt.analyze ldltOpts kMat
      val fac = SparseLdlt.factorize (sym, kMat)
      val xLdlt = SparseLdlt.solveVec (fac, rhs)
      val {pos, zero, neg} = SparseLdlt.inertia fac
      val {sign = detSign, logabsdet = logDet} = SparseLdlt.slogdet fac
      val resLdlt = vecNorm2 (Tensor.sub (SparseMat.matVec (kMat, xLdlt), rhs)) / vecNorm2 rhs
      val () = print ("  Inertia: pos=" ^ Int.toString pos
        ^ ", zero=" ^ Int.toString zero
        ^ ", neg=" ^ Int.toString neg ^ "\n")
      val () = print ("  nnz(L,D)=" ^ Int.toString (SparseLdlt.nnzFactor fac)
        ^ ", sign=" ^ Real.toString detSign
        ^ ", log|det|=" ^ fmtE logDet
        ^ ", relRes=" ^ fmtE resLdlt ^ "\n")
      val () = need (pos = nu andalso zero = 0 andalso neg = np,
                     "exact Stokes inertia (pos=nu, zero=0, neg=np)")
      val () = need (resLdlt < 1.0e~11, "SparseLdlt backward error < 1e-11")

      val _ = print "=== 2. Iterative Solvers: MINRES & GMRES + ILUTP ===\n"
      val opK = LinearOp.fromSparse kMat
      val kOpts : SparseKrylov.options = {
        rtol = 1.0e~10,
        atol = 0.0,
        maxIter = 500,
        restart = 30,
        outerK = #outerK SparseKrylov.defaultOptions,
        s = #s SparseKrylov.defaultOptions,
        ell = #ell SparseKrylov.defaultOptions,
        damp = 0.0,
        btol = #btol SparseKrylov.defaultOptions,
        conlim = #conlim SparseKrylov.defaultOptions,
        precondSide = SparseKrylov.Left,
        callback = NONE
      }
      val rMinresPlain = SparseKrylov.minres kOpts {a = opK, b = rhs, x0 = NONE, precond = NONE}

      (* SPD block-diagonal Stokes preconditioner: diag(A^-1, I_p) *)
      val cholA = SparseChol.factorize (SparseChol.analyze SparseChol.defaultOptions aMat, aMat)
      val pBlock = LinearOp.fromFn TensorDtype.f64 {
        shape = (n, n),
        matvec = fn v =>
          let
            val vu = Tensor.slice (v, [Tensor.Range {start = SOME 0, stop = SOME nu, step = NONE}])
            val vp = Tensor.slice (v, [Tensor.Range {start = SOME nu, stop = SOME n, step = NONE}])
            val zu = SparseChol.solveVec (cholA, vu)
          in
            Tensor.concat {axis = 0} [zu, vp]
          end,
        rmatvec = NONE,
        matmat = NONE,
        rmatmat = NONE
      }
      val rMinresPrec = SparseKrylov.minres kOpts {a = opK, b = rhs, x0 = NONE, precond = SOME pBlock}

      val ilutp = SparsePrecond.build (SparsePrecond.PrecondIlutp {
        dropTol = 1.0e~4, fillFactor = 8.0, pivTol = 0.1
      }) kMat
      val rGmresIlutp = SparseKrylov.gmres kOpts {a = opK, b = rhs, x0 = NONE, precond = SOME ilutp}

      val diffMinres = vecNorm2 (Tensor.sub (#solution rMinresPrec, xLdlt)) / vecNorm2 xLdlt
      val diffGmres = vecNorm2 (Tensor.sub (#solution rGmresIlutp, xLdlt)) / vecNorm2 xLdlt

      val summary =
        "  MINRES (plain):      iters=" ^ Int.toString (#iterations rMinresPlain)
        ^ " relRes=" ^ fmtE (#relativeResidual rMinresPlain) ^ "\n"
        ^ "  MINRES (block-SPD):  iters=" ^ Int.toString (#iterations rMinresPrec)
        ^ " relRes=" ^ fmtE (#relativeResidual rMinresPrec)
        ^ " diff=" ^ fmtE diffMinres ^ "\n"
        ^ "  GMRES  (ILUTP):      iters=" ^ Int.toString (#iterations rGmresIlutp)
        ^ " relRes=" ^ fmtE (#relativeResidual rGmresIlutp)
        ^ " diff=" ^ fmtE diffGmres ^ "\n"
      val () = print summary

      val () = need (#converged rMinresPlain andalso #converged rMinresPrec andalso #converged rGmresIlutp,
                     "all Stokes Krylov solvers converged")
      val () = need (#iterations rMinresPrec < #iterations rMinresPlain,
                     "block preconditioner reduces MINRES iterations")
      val () = need (diffMinres < 1.0e~7 andalso diffGmres < 1.0e~7,
                     "MINRES & GMRES match SparseLdlt solution")

      val () = writeText (OS.Path.concat (dir, "stokes_summary.txt"), summary)
      val () = print ("  Wrote stokes_summary.txt to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: stokes_saddle_ldlt_minres [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "stokes_saddle_ldlt_minres OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "stokes_saddle_ldlt_minres OK!\n")
end
