(* Standalone Rune-only example: Graph Laplacians via GraphSparse.normalizedLaplacian,
   interior/Fiedler eigenpairs via shift-invert SparseEigen.eigsh and
   AMG-preconditioned SparseEigen.lobpcg, non-symmetric Markov transition spectra
   via Krylov-Schur SparseEigen.eigs, and SVG export via SparsePlot.spectrumPlot.
   Supports --out DIR and -h/--help. *)
structure LaplacianShiftInvertEigenExample =
struct
  fun need (ok : bool, msg : string) : unit =
    if ok then () else raise Fail ("laplacian_shift_invert_eigen failed: " ^ msg)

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

  (* Build an undirected 6x6 2D grid graph with a slightly weaker central seam *)
  fun buildGridGraph (g : int) : GraphCsr.t =
    let
      val n = g * g
      val edgesRef = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
      fun add (u, v, w) =
        edgesRef := {src = u, dst = v, weight = w, directed = false} :: !edgesRef
      fun lpR r =
        if r >= g then ()
        else
          let
            fun lpC c =
              if c >= g then ()
              else
                let
                  val u = r * g + c
                  val () =
                    if c + 1 < g then
                      let val w = if c = g div 2 - 1 then 0.25 else 1.0
                      in add (u, u + 1, w) end
                    else ()
                  val () =
                    if r + 1 < g then add (u, u + g, 1.0) else ()
                in
                  lpC (c + 1)
                end
          in
            lpC 0; lpR (r + 1)
          end
    in
      lpR 0;
      GraphCsr.fromEdges {direction = GraphCsr.Undirected, nodeCount = n, edges = !edgesRef}
    end

  (* Build a directed weighted Markov / advection graph on n nodes *)
  fun buildMarkovAdvectionGraph (n : int) : GraphCsr.t =
    let
      val edgesRef = ref ([] : {src : int, dst : int, weight : real, directed : bool} list)
      fun add (u, v, w) =
        edgesRef := {src = u, dst = v, weight = w, directed = true} :: !edgesRef
      fun lp i =
        if i >= n then ()
        else
          (add (i, i, 0.2);
           add (i, (i + 1) mod n, 0.55);
           add (i, (i + n - 1) mod n, 0.15);
           add (i, (i + 5) mod n, 0.10);
           lp (i + 1))
    in
      lp 0;
      GraphCsr.fromEdges {direction = GraphCsr.Directed, nodeCount = n, edges = !edgesRef}
    end

  fun sortAsc (xs : real list) : real list =
    let
      fun ins x [] = [x]
        | ins x (y :: ys) = if x <= y then x :: y :: ys else y :: ins x ys
    in
      List.foldl (fn (x, acc) => ins x acc) [] xs
    end

  fun runInDir (dir : string) : unit =
    let
      val _ = print "=== 1. GraphSparse.normalizedLaplacian & Shift-Invert eigsh ===\n"
      val g = buildGridGraph 6
      val vw = GraphCsr.fullView g
      val lNorm = GraphSparse.normalizedLaplacian {weighted = true} vw
      val n = SparseMat.rows lNorm
      val () = need (n = 36 andalso SparseMat.isSymmetric {tol = 1.0e~12} lNorm,
                     "normalizedLaplacian is 36x36 symmetric")

      val shiftOpts : SparseEigen.eigsh_options = {
        k = 4,
        which = SparseEigen.LargestMag,
        tol = 1.0e~10,
        maxIter = 400,
        ncv = SOME 16,
        mode = SparseEigen.ModeShiftInvert 0.08,
        seed = 0w42
      }
      val resShift = SparseEigen.eigsh shiftOpts {a = lNorm, b = NONE}
      val () = need (#converged resShift, "shift-invert eigsh converged")
      val valsShift = sortAsc (Tensor.toList (#values resShift))
      val lam0 = List.nth (valsShift, 0)
      val lam1 = List.nth (valsShift, 1)
      val () = print ("  Shift-invert eigenvalues near 0.08: "
        ^ String.concatWith ", " (List.map fmtE valsShift) ^ "\n")
      val () = need (Real.abs lam0 < 1.0e~8 andalso lam1 > 1.0e~3,
                     "zero trivial eigenvalue and positive Fiedler value")

      val _ = print "=== 2. AMG-Preconditioned LOBPCG on Shifted Laplacian ===\n"
      val lShifted = SparseMat.add (lNorm, SparseMat.scale (0.05, SparseMat.eye TensorDtype.f64 n))
      val amgOp = SparsePrecond.build (SparsePrecond.PrecondAmg SparsePrecond.defaultAmgOptions) lShifted
      val lobOpts : SparseEigen.lobpcg_options = {
        k = 3,
        largest = false,
        tol = 1.0e~8,
        maxIter = 200,
        seed = 0w99
      }
      val resLob = SparseEigen.lobpcg lobOpts {
        a = LinearOp.fromSparse lShifted,
        b = NONE,
        precond = SOME amgOp,
        x0 = NONE
      }
      val () = need (#converged resLob, "AMG-preconditioned LOBPCG converged")
      val valsLob = List.map (fn v => v - 0.05) (sortAsc (Tensor.toList (#values resLob)))
      val () = print ("  LOBPCG smallest eigenvalues: "
        ^ String.concatWith ", " (List.map fmtE valsLob) ^ "\n")
      val () = need (Real.abs (List.nth (valsLob, 0) - lam0) < 1.0e~6
                     andalso Real.abs (List.nth (valsLob, 1) - lam1) < 1.0e~6,
                     "LOBPCG agrees with shift-invert eigsh")

      val _ = print "=== 3. Non-Symmetric Markov/Advection Spectrum via eigs & svds ===\n"
      val gMarkov = buildMarkovAdvectionGraph 30
      val pMat = GraphSparse.transitionMatrix {weighted = true} (GraphCsr.fullView gMarkov)
      val eigsOpts : SparseEigen.eigs_options = {
        k = 6,
        which = SparseEigen.LM,
        tol = 1.0e~10,
        maxIter = 400,
        ncv = SOME 18,
        sigma = NONE,
        seed = 0w7
      }
      val resEigs = SparseEigen.eigs eigsOpts {a = pMat, b = NONE}
      val () = need (#converged resEigs, "Krylov-Schur eigs converged on Markov matrix")
      val cVals = Tensor.toList (#values resEigs)
      val maxMag = List.foldl (fn ({re, im}, acc) =>
        Real.max (acc, Math.sqrt (re * re + im * im))) 0.0 cVals
      val hasPerron = List.exists (fn {re, im} =>
        Real.abs (re - 1.0) < 1.0e~8 andalso Real.abs im < 1.0e~8) cVals
      val () = print ("  Markov eigs max |lambda| = " ^ fmtE maxMag ^ "\n")
      val () = need (hasPerron andalso maxMag <= 1.0 + 1.0e~8,
                     "row-stochastic transition matrix has Perron eigenvalue 1.0")

      val svdRes = SparseEigen.svds {
        k = 6,
        which = SparseEigen.SvdLargest,
        tol = 1.0e~9,
        maxIter = 300,
        ncv = SOME 18,
        seed = 0w11
      } pMat
      val () = need (#converged svdRes, "svds converged")

      val _ = print "=== 4. Exporting Spectrum Plot to SVG ===\n"
      val book = FontBook.default ()
      val baseOpts = SparsePlot.defaultOpts
      val spOpts : SparsePlot.plot_opts = {
        title = SOME "Markov Advection Eigenvalues & Singular Values",
        xLabel = #xLabel baseOpts,
        yLabel = #yLabel baseOpts,
        widthPt = 540.0,
        heightPt = 280.0,
        theme = #theme baseOpts
      }
      val fig = SparsePlot.spectrumPlot spOpts {
        eigenvalues = SOME (#values resEigs),
        singularValues = SOME (#s svdRes)
      }
      val svgText = Svg.toString (SvgDraw.fromDraw (Plot.toDraw book fig))
      val () = need (String.isSubstring "<svg" svgText, "SVG output valid")
      val () = writeText (OS.Path.concat (dir, "laplacian_spectrum.svg"), svgText)
      val () = print ("  Wrote laplacian_spectrum.svg to " ^ dir ^ "\n")
    in
      ()
    end

  val () =
    case parseArgs (CommandLine.arguments ()) of
      Help => print "Usage: laplacian_shift_invert_eigen [--out DIR] [-h|--help]\n"
    | Run NONE => (withTempDir runInDir; print "laplacian_shift_invert_eigen OK!\n")
    | Run (SOME d) => (ensureDir d; runInDir d; print "laplacian_shift_invert_eigen OK!\n")
end
