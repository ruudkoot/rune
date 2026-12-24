(* Standalone Rune-only example: 2D/3D Poisson FEM stiffness assembly via
   SparseMat.kronsum & CooBuilder, comparing SparseChol fill-in across Natural,
   RCM, AMD, and Nested Dissection orderings against PCG + Ruge-Stuben and
   Smoothed Aggregation AMG, and exporting orderingComparePlot and
   krylovConvergencePlot to SVG. Supports --out DIR and -h/--help. *)
structure PoissonAmgVsCholExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("poisson_amg_vs_chol failed: " ^ msg)

  fun fmt2 (x : real) : string = Real.fmt (StringCvt.FIX (SOME 2)) x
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

  fun buildTridiag1D (n : int) : SparseMat.f64 =
    let
      val b = SparseBuild.CooBuilder.create TensorDtype.f64 (n, n)
      fun lp i =
        if i >= n then ()
        else
          (SparseBuild.CooBuilder.push (b, i, i, 2.0);
           if i + 1 < n then
             (SparseBuild.CooBuilder.push (b, i, i + 1, ~1.0);
              SparseBuild.CooBuilder.push (b, i + 1, i, ~1.0))
           else ();
           lp (i + 1))
    in
      lp 0;
      SparseBuild.CooBuilder.toCsr SparseBuild.Sum b
    end

  fun vecNorm2 (t : Tensor.f64) : real =
    Tensor.item (Tensor.norm {kind = Tensor.NormFrobenius, axes = NONE, keepdims = false} t)

  fun runInDir (dir : string) : unit =
    let
      val _ = print "=== 1. 2D & 3D Poisson Stiffness Assembly via kronsum + CooBuilder ===\n"
      val t1d16 = buildTridiag1D 16
      val a2d = SparseMat.kronsum (t1d16, t1d16)
      val n2d = SparseMat.rows a2d
      val () = need (n2d = 256, "2D Poisson 16x16 dimension")

      val t1d6 = buildTridiag1D 6
      val a3d = SparseMat.kronsum (t1d6, SparseMat.kronsum (t1d6, t1d6))
      val () = need (SparseMat.rows a3d = 216, "3D Poisson 6x6x6 dimension")

      val _ = print "=== 2. SparseChol Ordering Fill-In Comparison (Natural vs RCM vs AMD vs ND) ===\n"
      fun cholOpts ord : SparseChol.options = {
        ordering = ord,
        supernodal = true,
        relaxMerge = 4,
        refineSteps = 1,
        limits = SparseError.defaultLimits
      }
      val ords = [
        ("Natural", SparseOrder.Natural),
        ("RCM", SparseOrder.Rcm),
        ("AMD", SparseOrder.Amd),
        ("ND", SparseOrder.NestedDissection)
      ]
      fun analyzeOne (label, ord) =
        let
          val sym = SparseChol.analyze (cholOpts ord) a2d
          val fac = SparseChol.factorize (sym, a2d)
          val nnzL = SparseChol.nnzFactor fac
          val () = print ("  " ^ label ^ ": nnz(L) = " ^ Int.toString nnzL ^ "\n")
        in
          (label, fac, nnzL)
        end
      val cholResults = List.map analyzeOne ords
      val nnzNat = #3 (List.nth (cholResults, 0))
      val nnzAmd = #3 (List.nth (cholResults, 2))
      val nnzNd = #3 (List.nth (cholResults, 3))
      val () = need (nnzAmd < nnzNat andalso nnzNd < nnzNat, "AMD/ND reduce fill-in vs Natural")

      val rhs2d = Tensor.tabulate TensorDtype.f64 ([n2d], fn (i :: _) =>
        let
          val r = i div 16
          val c = i mod 16
        in
          Math.sin (Real.fromInt (r + 1) * 0.25) + 0.5 * Math.cos (Real.fromInt (c + 1) * 0.3)
        end
        | [] => 0.0)
      val xChol = SparseChol.solve (cholOpts SparseOrder.Amd) (a2d, rhs2d)
      val resChol = vecNorm2 (Tensor.sub (SparseMat.matVec (a2d, xChol), rhs2d)) / vecNorm2 rhs2d
      val () = need (resChol < 1.0e~12, "Cholesky 2D Poisson relative residual")

      val xChol3d = SparseChol.solve (cholOpts SparseOrder.NestedDissection) (a3d, Tensor.ones TensorDtype.f64 [216])
      val res3d = vecNorm2 (Tensor.sub (SparseMat.matVec (a3d, xChol3d), Tensor.ones TensorDtype.f64 [216]))
      val () = need (res3d < 1.0e~11, "Cholesky 3D Poisson residual")

      val _ = print "=== 3. Krylov CG vs Classical & Smoothed-Aggregation AMG Preconditioning ===\n"
      val op2d = LinearOp.fromSparse a2d
      val kOpts : SparseKrylov.options = {
        rtol = 1.0e~9,
        atol = 0.0,
        maxIter = 400,
        restart = #restart SparseKrylov.defaultOptions,
        outerK = #outerK SparseKrylov.defaultOptions,
        s = #s SparseKrylov.defaultOptions,
        ell = #ell SparseKrylov.defaultOptions,
        damp = 0.0,
        btol = #btol SparseKrylov.defaultOptions,
        conlim = #conlim SparseKrylov.defaultOptions,
        precondSide = SparseKrylov.Left,
        callback = NONE
      }
      val rPlain = SparseKrylov.cg kOpts {a = op2d, b = rhs2d, x0 = NONE, precond = NONE}
      val pJacobi = SparsePrecond.build SparsePrecond.PrecondJacobi a2d
      val rJacobi = SparseKrylov.cg kOpts {a = op2d, b = rhs2d, x0 = NONE, precond = SOME pJacobi}

      val dAmg = SparsePrecond.defaultAmgOptions
      val amgClassicalOpts : SparsePrecond.amg_options = {
        method = SparsePrecond.AmgClassical,
        cycle = SparsePrecond.VCycle,
        theta = 0.25,
        omega = #omega dAmg,
        smoother = SparsePrecond.SmoothGaussSeidel,
        preSmooth = 1,
        postSmooth = 1,
        maxLevels = 12,
        coarseSize = 16
      }
      val hClass = SparsePrecond.setupAmg amgClassicalOpts a2d
      val rAmgClass = SparseKrylov.cg kOpts {
        a = op2d, b = rhs2d, x0 = NONE, precond = SOME (SparsePrecond.amgAsLinearOp hClass)
      }

      val amgSaOpts : SparsePrecond.amg_options = {
        method = SparsePrecond.AmgSmoothedAggregation,
        cycle = SparsePrecond.VCycle,
        theta = 0.08,
        omega = 4.0 / 3.0,
        smoother = SparsePrecond.SmoothSsor 1.0,
        preSmooth = 1,
        postSmooth = 1,
        maxLevels = 12,
        coarseSize = 16
      }
      val hSa = SparsePrecond.setupAmg amgSaOpts a2d
      val rAmgSa = SparseKrylov.cg kOpts {
        a = op2d, b = rhs2d, x0 = NONE, precond = SOME (SparsePrecond.amgAsLinearOp hSa)
      }

      val () = print ("  Unpreconditioned CG: iters=" ^ Int.toString (#iterations rPlain)
        ^ " relRes=" ^ fmtE (#relativeResidual rPlain) ^ "\n")
      val () = print ("  Jacobi-PCG:        iters=" ^ Int.toString (#iterations rJacobi)
        ^ " relRes=" ^ fmtE (#relativeResidual rJacobi) ^ "\n")
      val () = print ("  Classical-AMG PCG: iters=" ^ Int.toString (#iterations rAmgClass)
        ^ " levels=" ^ Int.toString (SparsePrecond.amgLevels hClass)
        ^ " opC=" ^ fmt2 (SparsePrecond.operatorComplexity hClass)
        ^ " relRes=" ^ fmtE (#relativeResidual rAmgClass) ^ "\n")
      val () = print ("  SA-AMG PCG:        iters=" ^ Int.toString (#iterations rAmgSa)
        ^ " levels=" ^ Int.toString (SparsePrecond.amgLevels hSa)
        ^ " opC=" ^ fmt2 (SparsePrecond.operatorComplexity hSa)
        ^ " relRes=" ^ fmtE (#relativeResidual rAmgSa) ^ "\n")

      val () = need (#converged rPlain andalso #converged rAmgClass andalso #converged rAmgSa,
                     "all CG variants converged")
      val () = need (#iterations rAmgSa < #iterations rPlain andalso #iterations rAmgClass < #iterations rPlain,
                     "AMG-PCG reduces iterations vs plain CG")

      val diffSa = vecNorm2 (Tensor.sub (#solution rAmgSa, xChol)) / vecNorm2 xChol
      val () = need (diffSa < 1.0e~7, "SA-AMG PCG agrees with SparseChol")

      val _ = print "=== 4. Exporting Ordering & Krylov Convergence SVG Plots ===\n"
      val book = FontBook.default ()
      val baseOpts = SparsePlot.defaultOpts
      val ordOpts : SparsePlot.plot_opts = {
        title = SOME "2D Poisson (16x16) Ordering & Cholesky Fill-In",
        xLabel = #xLabel baseOpts,
        yLabel = #yLabel baseOpts,
        widthPt = 640.0,
        heightPt = 260.0,
        theme = #theme baseOpts
      }
      val figOrd = SparsePlot.orderingComparePlot ordOpts {orderings = ords, showCholFill = true} a2d
      val svgOrd = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book figOrd))
      val ordPath = OS.Path.concat (dir, "poisson_orderings.svg")
      val () = writeText (ordPath, svgOrd)

      val convOpts : SparsePlot.plot_opts = {
        title = SOME "2D Poisson: CG vs Jacobi vs AMG Preconditioning",
        xLabel = SOME "Iteration",
        yLabel = SOME "Residual Norm",
        widthPt = 480.0,
        heightPt = 300.0,
        theme = #theme baseOpts
      }
      val figConv = SparsePlot.krylovConvergencePlot convOpts {
        curves = [
          {label = "CG (unprecond)", history = #history rPlain},
          {label = "Jacobi-PCG", history = #history rJacobi},
          {label = "Classical AMG-PCG", history = #history rAmgClass},
          {label = "SA-AMG-PCG", history = #history rAmgSa}
        ]
      }
      val svgConv = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book figConv))
      val convPath = OS.Path.concat (dir, "poisson_krylov.svg")
      val () = writeText (convPath, svgConv)
      val () = need (String.isSubstring "<svg" svgOrd andalso String.isSubstring "<svg" svgConv,
                     "SVG documents emitted")
      val () = print ("  Wrote poisson_orderings.svg & poisson_krylov.svg to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: poisson_amg_vs_chol [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "poisson_amg_vs_chol OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "poisson_amg_vs_chol OK!\n")
end
